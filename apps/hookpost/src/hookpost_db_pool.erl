%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db_pool
%%         PostgreSQL connection pool management using pooler
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db_pool).
-author(manukyangev).

-export([start/0, stop/0, with_conn/1]).

%%-----------------------------------------------------------------------------
%%  @doc    start
%%          Start the PostgreSQL connection pool
%%
-spec start() -> ok | {error, term()}.

start() ->
    Password = hookpost_env:get("DB_PASSWORD"),
    Options = #{
        host => hookpost_env:get("DB_HOST"),
        port => hookpost_env:get_integer("DB_PORT"),
        username => hookpost_env:get("DB_USER"),
        password => fun() -> Password end,
        database => hookpost_env:get("DB_NAME")
    },
    case check_connection(Options) of
        ok ->
            {ok, InitCount} = application:get_env(hookpost, db_pool_init_count),
            {ok, MaxCount} = application:get_env(hookpost, db_pool_max_count),
            {ok, _} = pooler:new_pool(#{
                name => ?MODULE,
                init_count => InitCount,
                max_count => MaxCount,
                start_mfa => {epgsql, connect, [Options]}
            }),
            ok;
        {error, Reason} ->
            logger:error(
                "Cannot connect to PostgreSQL at ~s:~b: ~p. "
                "Try: docker compose up -d",
                [maps:get(host, Options), maps:get(port, Options), Reason]
            ),
            {error, Reason}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    stop
%%          Stop and remove the PostgreSQL connection pool
%%
-spec stop() -> ok | {error, term()}.

stop() ->
    pooler:rm_pool(?MODULE).

%%-----------------------------------------------------------------------------
%%  @doc    with_conn
%%          Borrow a connection from the pool, run Fun, and return it
%%
-spec with_conn(fun((epgsql:connection()) -> Result)) ->
    Result | {error, no_db_connection}.

with_conn(Fun) ->
    {ok, Timeout} = application:get_env(hookpost, db_pool_take_timeout_ms),
    case pooler:take_member(?MODULE, Timeout) of
        error_no_members ->
            {error, no_db_connection};
        Conn ->
            try Fun(Conn) of
                Result ->
                    pooler:return_member(?MODULE, Conn, ok),
                    Result
            catch
                Class:Reason:Stack ->
                    pooler:return_member(?MODULE, Conn, fail),
                    erlang:raise(Class, Reason, Stack)
            end
    end.

%%-----------------------------------------------------------------------------
%%  @doc    check_connection
%%          Verify PostgreSQL connectivity in an isolated process
%%
-spec check_connection(map()) -> ok | {error, term()}.

check_connection(Options) ->
    Parent = self(),
    {Pid, Ref} = spawn_monitor(fun() ->
        _ = process_flag(trap_exit, true),
        Result =
            case epgsql:connect(Options) of
                {ok, Conn} -> epgsql:close(Conn);
                {error, Reason} -> {error, Reason}
            end,
        Parent ! {self(), Result}
    end),
    receive
        {Pid, Result} ->
            _ = erlang:demonitor(Ref, [flush]),
            Result;
        {'DOWN', Ref, process, Pid, Reason} ->
            {error, Reason}
    end.
