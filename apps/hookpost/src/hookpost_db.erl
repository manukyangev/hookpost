-module(hookpost_db).
-behaviour(gen_server).

-export([start_link/0, insert_event/2]).
-export([init/1, handle_call/3, handle_cast/2]).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

insert_event(Url, PayloadJson) ->
    gen_server:call(?MODULE, {insert, Url, PayloadJson}).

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

handle_call({insert, Url, Payload}, _From, Conn) ->
    Sql = "INSERT INTO events (url, payload) VALUES ($1, $2) RETURNING id",
    Reply =
        case epgsql:equery(Conn, Sql, [Url, Payload]) of
            {ok, 1, _Columns, [{Id}]} -> {ok, Id};
            {error, Reason} -> {error, Reason}
        end,
    {reply, Reply, Conn}.

handle_cast(_Msg, Conn) ->
    {noreply, Conn}.
