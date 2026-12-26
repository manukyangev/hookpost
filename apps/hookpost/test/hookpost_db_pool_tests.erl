%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db_pool_tests
%%         Tests for PostgreSQL connection pool startup configuration
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db_pool_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

missing_env_test() ->
    with_env("DB_HOST", false, fun() ->
        ?assertError({missing_env, "DB_HOST"}, hookpost_db_pool:start())
    end).

invalid_port_test() ->
    with_env("DB_PORT", "abc", fun() ->
        ?assertError(badarg, hookpost_db_pool:start())
    end).

unreachable_db_test() ->
    {ok, _} = application:ensure_all_started(pooler),
    {ok, _} = application:ensure_all_started(epgsql),
    with_env("DB_PORT", "1", fun() ->
        ?assertMatch({error, _}, hookpost_db_pool:start())
    end).

with_env(Name, Value, Fun) ->
    Old = os:getenv(Name),
    put_env(Name, Value),
    try
        Fun()
    after
        put_env(Name, Old)
    end.

put_env(Name, false) -> os:unsetenv(Name);
put_env(Name, Value) -> os:putenv(Name, Value).
