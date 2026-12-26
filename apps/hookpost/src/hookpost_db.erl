%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db
%%         PostgreSQL persistence for webhook events
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db).
-author(manukyangev).

-export([insert_event/2, get_event/1, set_status/2, record_failure/2, claim_due/0]).

%%-----------------------------------------------------------------------------
%%  @doc    query
%%          Execute a parameterized SQL query using a pooled connection
%%
-spec query(string(), [term()]) -> tuple().

query(Sql, Params) ->
    hookpost_db_pool:with_conn(fun(Conn) -> epgsql:equery(Conn, Sql, Params) end).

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
%%  @doc    record_failure
%%          Increment attempts, schedule retry or mark dead, and return status
%%
-spec record_failure(integer(), pos_integer()) -> {ok, binary()} | {error, term()}.

record_failure(Id, MaxAttempts) ->
    Sql =
        "UPDATE events SET attempts = attempts + 1, "
        "status = CASE WHEN attempts + 1 >= $2 THEN 'dead' ELSE 'failed' END, "
        "next_attempt_at = now() + (power(2, attempts) + random()) * interval '1 second', "
        "updated_at = now() WHERE id = $1 RETURNING status",
    case query(Sql, [Id, MaxAttempts]) of
        {ok, 1, _, [{Status}]} -> {ok, Status};
        {ok, 0, _, []} -> {error, not_found};
        {error, Reason} -> {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    claim_due
%%          Claim failed events whose retry time is due and return their IDs
%%
-spec claim_due() -> {ok, [integer()]} | {error, term()}.

claim_due() ->
    Sql =
        "UPDATE events SET status = 'pending', updated_at = now() "
        "WHERE status = 'failed' AND next_attempt_at <= now() RETURNING id",
    case query(Sql, []) of
        {ok, _, _, Rows} -> {ok, [Id || {Id} <- Rows]};
        {error, Reason} -> {error, Reason}
    end.
