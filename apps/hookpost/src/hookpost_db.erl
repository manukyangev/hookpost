-module(hookpost_db).
-behaviour(gen_server).

-export([start_link/0, insert_event/2, get_event/1, set_status/2]).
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
%%          Handle synchronous insert, get, and set_status database requests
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
    {reply, Reply, Conn}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_cast
%%          Handle asynchronous cast messages (no-op)
%%
handle_cast(_Msg, Conn) ->
    {noreply, Conn}.
