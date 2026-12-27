%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db
%%         PostgreSQL persistence for webhook events
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db).
-author(manukyangev).

-export([
    insert_event/2,
    get_event/1,
    set_status/2,
    mark_delivered/2,
    record_failure/3,
    claim_batch/1
]).

%%-----------------------------------------------------------------------------
%%  @doc    query
%%          Execute a parameterized SQL query using a pooled connection
%%
-spec query(string(), [term()]) -> tuple().

query(Sql, Params) ->
    hookpost_db_pool:with_conn(fun(Conn) ->
        epgsql:equery(Conn, Sql, Params)
    end).

%%-----------------------------------------------------------------------------
%%  @doc    insert_event
%%          Insert a new webhook event and return its ID
%%
-spec insert_event(binary(), binary()) -> {ok, integer()} | {error, term()}.

insert_event(Url, PayloadJson) ->
    Sql = "INSERT INTO events (url, payload) VALUES ($1, $2) RETURNING id",
    case query(Sql, [Url, PayloadJson]) of
        {ok, 1, _, [{Id}]} -> {ok, Id};
        {error, Reason} -> {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    get_event
%%          Fetch a webhook event by ID
%%
-spec get_event(integer()) -> {ok, map()} | {error, term()}.

get_event(Id) ->
    Sql = "SELECT url, payload, status FROM events WHERE id = $1",
    case query(Sql, [Id]) of
        {ok, _Columns, [{Url, Payload, Status}]} ->
            {ok, #{id => Id, url => Url, payload => Payload, status => Status}};
        {ok, _Columns, []} ->
            {error, not_found};
        {error, Reason} ->
            {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    set_status
%%          Update the delivery status of a webhook event by ID
%%
-spec set_status(integer(), binary()) -> ok | {error, term()}.

set_status(Id, Status) ->
    Sql = "UPDATE events SET status = $2, updated_at = now() WHERE id = $1",
    case query(Sql, [Id, Status]) of
        {ok, 1} -> ok;
        {ok, 0} -> {error, not_found};
        {error, Reason} -> {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    mark_delivered
%%          Mark a running webhook event as delivered for the given attempt
%%
-spec mark_delivered(integer(), pos_integer()) -> ok | {error, term()}.

mark_delivered(Id, Attempts) ->
    Sql =
        "UPDATE events SET status = 'delivered', "
        "updated_at = now() "
        "WHERE id = $1 AND status = 'running' AND attempts = $2",
    case query(Sql, [Id, Attempts]) of
        {ok, 1} -> ok;
        {ok, 0} -> {error, stale};
        {error, Reason} -> {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    record_failure
%%          Record the failure of the event
%%
-spec record_failure(integer(), pos_integer(), pos_integer()) ->
    ok | {error, term()}.

record_failure(Id, Attempts, MaxAttempts) ->
    Sql =
        "UPDATE events SET status = CASE WHEN attempts >= $3 "
        "THEN 'dead' ELSE 'failed' END, "
        "next_attempt_at = now() + "
        "(power(2, attempts - 1) + random()) * interval '1 second', "
        "updated_at = now() "
        "WHERE id = $1 AND status = 'running' AND attempts = $2",
    case query(Sql, [Id, Attempts, MaxAttempts]) of
        {ok, 1} -> ok;
        {ok, 0} -> {error, stale};
        {error, Reason} -> {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    claim_batch
%%          Claim a batch of due webhook events for delivery
%%
-spec claim_batch(pos_integer()) -> {ok, [map()]} | {error, term()}.

claim_batch(Limit) ->
    Sql =
        "WITH due AS MATERIALIZED (SELECT id FROM events "
        "WHERE status IN ('pending', 'failed', 'running') "
        "AND next_attempt_at <= now() "
        "ORDER BY next_attempt_at FOR UPDATE SKIP LOCKED LIMIT $1) "
        "UPDATE events e SET status = 'running', "
        "attempts = e.attempts + 1, "
        "next_attempt_at = now() + interval '60 seconds', "
        "updated_at = now() FROM due WHERE e.id = due.id "
        "RETURNING e.id, e.url, e.payload, e.attempts",
    case query(Sql, [Limit]) of
        {ok, _, _, Rows} ->
            {ok, [
                #{id => I, url => U, payload => P, attempts => A}
             || {I, U, P, A} <- Rows
            ]};
        {error, Reason} ->
            {error, Reason}
    end.
