-module(hookpost_db_tests).

-include_lib("eunit/include/eunit.hrl").

get_event_test_() ->
    {setup, fun setup/0, fun cleanup/1, fun(_Pid) ->
        [
            {"returns event map when found", fun get_event_found/0},
            {"returns not_found when no rows match", fun get_event_not_found/0},
            {"returns error when query fails", fun get_event_db_error/0}
        ]
    end}.

setup() ->
    os:putenv("DB_HOST", "127.0.0.1"),
    os:putenv("DB_PORT", "5432"),
    os:putenv("DB_NAME", "hookpost"),
    os:putenv("DB_USER", "hookpost"),
    os:putenv("DB_PASSWORD", "secret"),
    meck:new(epgsql, [non_strict]),
    meck:expect(epgsql, connect, fun(_Opts) -> {ok, fake_conn} end),
    {ok, Pid} = hookpost_db:start_link(),
    Pid.

cleanup(Pid) ->
    case is_process_alive(Pid) of
        true -> gen_server:stop(Pid);
        false -> ok
    end,
    meck:unload(epgsql),
    os:unsetenv("DB_HOST"),
    os:unsetenv("DB_PORT"),
    os:unsetenv("DB_NAME"),
    os:unsetenv("DB_USER"),
    os:unsetenv("DB_PASSWORD").

get_event_found() ->
    Url = <<"https://example.com/hook">>,
    Payload = <<"{\"event\":\"ping\"}">>,
    Status = <<"pending">>,
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, "SELECT url, payload, status FROM events WHERE id = $1", [42]) ->
            {ok, [], [{Url, Payload, Status}]}
        end
    ),
    ?assertEqual(
        {ok, #{id => 42, url => Url, payload => Payload, status => Status}},
        hookpost_db:get_event(42)
    ),
    ?assert(meck:validate(epgsql)).

get_event_not_found() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, "SELECT url, payload, status FROM events WHERE id = $1", [999]) ->
            {ok, [], []}
        end
    ),
    ?assertEqual({error, not_found}, hookpost_db:get_event(999)),
    ?assert(meck:validate(epgsql)).

get_event_db_error() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, "SELECT url, payload, status FROM events WHERE id = $1", [1]) ->
            {error, connection_closed}
        end
    ),
    ?assertEqual({error, connection_closed}, hookpost_db:get_event(1)),
    ?assert(meck:validate(epgsql)).
