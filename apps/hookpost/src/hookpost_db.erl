%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db
%%         PostgreSQL persistence for webhook events
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db).
-author(manukyangev).

-behaviour(gen_server).

-export([start_link/0, insert_event/2, get_event/1, set_status/2, record_failure/2, claim_due/0]).
-export([init/1, handle_call/3, handle_cast/2]).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start the hookpost_db gen_server locally
%%
start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

%%-----------------------------------------------------------------------------
%%  @doc    insert_event
%%          Insert a new webhook event and return its ID
%%
-spec insert_event(binary(), binary()) -> {ok, integer()} | {error, term()}.

insert_event(Url, PayloadJson) ->
    gen_server:call(?MODULE, {insert, Url, PayloadJson}).

%%-----------------------------------------------------------------------------
%%  @doc    get_event
%%          Fetch a webhook event by ID
%%
-spec get_event(integer()) -> {ok, map()} | {error, term()}.

get_event(Id) ->
    gen_server:call(?MODULE, {get, Id}).

%%-----------------------------------------------------------------------------
%%  @doc    set_status
%%          Update the delivery status of a webhook event by ID
%%
-spec set_status(integer(), binary()) -> ok | {error, term()}.

set_status(Id, Status) ->
    gen_server:call(?MODULE, {set_status, Id, Status}).

%%-----------------------------------------------------------------------------
%%  @doc    record_failure
%%          Increment attempts, schedule retry or mark dead, and return status
%%
-spec record_failure(integer(), pos_integer()) -> {ok, binary()} | {error, term()}.

record_failure(Id, MaxAttempts) ->
    gen_server:call(?MODULE, {record_failure, Id, MaxAttempts}).

%%-----------------------------------------------------------------------------
%%  @doc    claim_due
%%          Claim failed events whose retry time is due and return their IDs
%%
-spec claim_due() -> {ok, [integer()]} | {error, term()}.

claim_due() ->
    gen_server:call(?MODULE, claim_due).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Connect to PostgreSQL using DB_* environment variables
%%
init([]) ->
    Host = hookpost_env:get("DB_HOST"),
    Port = hookpost_env:get_integer("DB_PORT"),
    Database = hookpost_env:get("DB_NAME"),
    Options = #{
        host => Host,
        port => Port,
        username => hookpost_env:get("DB_USER"),
        password => hookpost_env:get("DB_PASSWORD"),
        database => Database
    },
    case epgsql:connect(Options) of
        {ok, Conn} ->
            {ok, Conn};
        {error, Reason} ->
            logger:error(
                "Cannot connect to PostgreSQL at ~s:~b/~s: ~p. "
                "Is it running? Try: docker compose up -d",
                [Host, Port, Database, Reason]
            ),
            {stop, {db_connect_failed, Reason}}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    handle_call
%%          Handle synchronous database requests
%%
handle_call({insert, Url, Payload}, _From, Conn) ->
    Sql = "INSERT INTO events (url, payload) VALUES ($1, $2) RETURNING id",
    Reply =
        case epgsql:equery(Conn, Sql, [Url, Payload]) of
            {ok, 1, _Columns, [{Id}]} -> {ok, Id};
            {error, Reason} -> {error, Reason}
        end,
    {reply, Reply, Conn};
handle_call({get, Id}, _From, Conn) ->
    Sql = "SELECT url, payload, status FROM events WHERE id = $1",
    Reply =
        case epgsql:equery(Conn, Sql, [Id]) of
            {ok, _Columns, [{Url, Payload, Status}]} ->
                {ok, #{id => Id, url => Url, payload => Payload, status => Status}};
            {ok, _Columns, []} ->
                {error, not_found};
            {error, Reason} ->
                {error, Reason}
        end,
    {reply, Reply, Conn};
handle_call({set_status, Id, Status}, _From, Conn) ->
    Sql = "UPDATE events SET status = $2, updated_at = now() WHERE id = $1",
    Reply =
        case epgsql:equery(Conn, Sql, [Id, Status]) of
            {ok, 1} -> ok;
            {ok, 0} -> {error, not_found};
            {error, Reason} -> {error, Reason}
        end,
    {reply, Reply, Conn};
handle_call({record_failure, Id, MaxAttempts}, _From, Conn) ->
    Sql =
        "UPDATE events SET attempts = attempts + 1, "
        "status = CASE WHEN attempts + 1 >= $2 THEN 'dead' ELSE 'failed' END, "
        "next_attempt_at = now() + (power(2, attempts) + random()) * interval '1 second', "
        "updated_at = now() WHERE id = $1 RETURNING status",
    Reply =
        case epgsql:equery(Conn, Sql, [Id, MaxAttempts]) of
            {ok, 1, _, [{Status}]} -> {ok, Status};
            {ok, 0, _, []} -> {error, not_found};
            {error, Reason} -> {error, Reason}
        end,
    {reply, Reply, Conn};
handle_call(claim_due, _From, Conn) ->
    Sql =
        "UPDATE events SET status = 'pending', updated_at = now() "
        "WHERE status = 'failed' AND next_attempt_at <= now() RETURNING id",
    Reply =
        case epgsql:equery(Conn, Sql, []) of
            {ok, _, _, Rows} -> {ok, [Id || {Id} <- Rows]};
            {error, Reason} -> {error, Reason}
        end,
    {reply, Reply, Conn}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_cast
%%          Handle asynchronous cast messages (no-op)
%%
handle_cast(_Msg, Conn) ->
    {noreply, Conn}.
