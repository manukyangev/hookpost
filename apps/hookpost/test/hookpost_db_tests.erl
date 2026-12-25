%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_db_tests
%%         Tests for webhook event database operations
%%
%%-----------------------------------------------------------------------------

-module(hookpost_db_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

-define(DB_VARS, ["DB_HOST", "DB_PORT", "DB_NAME", "DB_USER", "DB_PASSWORD"]).

db_queries_test_() ->
    {setup, fun setup/0, fun cleanup/1, fun(_Ctx) ->
        [
            {"insert_event returns id on success", fun insert_event_success/0},
            {"insert_event returns error on query failure", fun insert_event_db_error/0},
            {"get_event returns event map when found", fun get_event_found/0},
            {"get_event returns not_found when no rows match", fun get_event_not_found/0},
            {"get_event returns error when query fails", fun get_event_db_error/0},
            {"set_status returns ok when updated", fun set_status_success/0},
            {"set_status returns not_found when 0 rows updated", fun set_status_not_found/0},
            {"set_status returns error on query failure", fun set_status_db_error/0},
            {"record_failure returns failed status", fun record_failure_failed/0},
            {"record_failure returns dead status", fun record_failure_dead/0},
            {"record_failure returns not_found when 0 rows updated",
                fun record_failure_not_found/0},
            {"record_failure returns error on query failure", fun record_failure_db_error/0},
            {"claim_due returns list of claimed ids", fun claim_due_with_rows/0},
            {"claim_due returns empty list when none due", fun claim_due_empty/0},
            {"claim_due returns error on query failure", fun claim_due_db_error/0}
        ]
    end}.

init_missing_env_test() ->
    Saved = save_env(["DB_HOST"]),
    os:unsetenv("DB_HOST"),
    try
        ?assertError({missing_env, "DB_HOST"}, hookpost_db:init([]))
    after
        restore_env(Saved)
    end.

init_invalid_port_test() ->
    Saved = save_env(["DB_HOST", "DB_PORT"]),
    os:putenv("DB_HOST", "127.0.0.1"),
    os:putenv("DB_PORT", "not_a_port"),
    try
        ?assertError(badarg, hookpost_db:init([]))
    after
        restore_env(Saved)
    end.

init_connect_failed_test() ->
    Saved = save_env(?DB_VARS),
    os:putenv("DB_HOST", "127.0.0.1"),
    os:putenv("DB_PORT", "5432"),
    os:putenv("DB_NAME", "hookpost"),
    os:putenv("DB_USER", "hookpost"),
    os:putenv("DB_PASSWORD", "secret"),
    meck:new(epgsql, [non_strict]),
    meck:expect(epgsql, connect, fun(_Opts) -> {error, econnrefused} end),
    try
        ?assertEqual({stop, {db_connect_failed, econnrefused}}, hookpost_db:init([])),
        ?assert(meck:validate(epgsql))
    after
        meck:unload(epgsql),
        restore_env(Saved)
    end.

setup() ->
    Saved = save_env(?DB_VARS),
    os:putenv("DB_HOST", "127.0.0.1"),
    os:putenv("DB_PORT", "5432"),
    os:putenv("DB_NAME", "hookpost"),
    os:putenv("DB_USER", "hookpost"),
    os:putenv("DB_PASSWORD", "hookpost"),
    meck:new(epgsql, [non_strict]),
    meck:expect(epgsql, connect, fun(_Opts) -> {ok, fake_conn} end),
    {ok, Pid} = hookpost_db:start_link(),
    {Pid, Saved}.

cleanup({Pid, Saved}) ->
    case is_process_alive(Pid) of
        true -> gen_server:stop(Pid);
        false -> ok
    end,
    meck:unload(epgsql),
    restore_env(Saved).

save_env(Vars) ->
    [{K, os:getenv(K)} || K <- Vars].

restore_env(Saved) ->
    lists:foreach(
        fun
            ({K, false}) -> os:unsetenv(K);
            ({K, V}) -> os:putenv(K, V)
        end,
        Saved
    ).

insert_event_success() ->
    Url = <<"https://example.com/hook">>,
    Payload = <<"{\"event\":\"ping\"}">>,
    meck:expect(
        epgsql,
        equery,
        fun(
            fake_conn,
            "INSERT INTO events (url, payload) VALUES ($1, $2) RETURNING id",
            [U, P]
        ) when U =:= Url, P =:= Payload ->
            {ok, 1, [], [{101}]}
        end
    ),
    ?assertEqual({ok, 101}, hookpost_db:insert_event(Url, Payload)),
    ?assert(meck:validate(epgsql)).

insert_event_db_error() ->
    Url = <<"https://example.com/hook">>,
    Payload = <<"{\"event\":\"ping\"}">>,
    meck:expect(
        epgsql,
        equery,
        fun(
            fake_conn,
            "INSERT INTO events (url, payload) VALUES ($1, $2) RETURNING id",
            [U, P]
        ) when U =:= Url, P =:= Payload ->
            {error, connection_closed}
        end
    ),
    ?assertEqual({error, connection_closed}, hookpost_db:insert_event(Url, Payload)),
    ?assert(meck:validate(epgsql)).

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

set_status_success() ->
    meck:expect(
        epgsql,
        equery,
        fun(
            fake_conn,
            "UPDATE events SET status = $2, updated_at = now() WHERE id = $1",
            [42, <<"delivered">>]
        ) ->
            {ok, 1}
        end
    ),
    ?assertEqual(ok, hookpost_db:set_status(42, <<"delivered">>)),
    ?assert(meck:validate(epgsql)).

set_status_not_found() ->
    meck:expect(
        epgsql,
        equery,
        fun(
            fake_conn,
            "UPDATE events SET status = $2, updated_at = now() WHERE id = $1",
            [999, <<"running">>]
        ) ->
            {ok, 0}
        end
    ),
    ?assertEqual({error, not_found}, hookpost_db:set_status(999, <<"running">>)),
    ?assert(meck:validate(epgsql)).

set_status_db_error() ->
    meck:expect(
        epgsql,
        equery,
        fun(
            fake_conn,
            "UPDATE events SET status = $2, updated_at = now() WHERE id = $1",
            [1, <<"running">>]
        ) ->
            {error, connection_closed}
        end
    ),
    ?assertEqual({error, connection_closed}, hookpost_db:set_status(1, <<"running">>)),
    ?assert(meck:validate(epgsql)).

record_failure_failed() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, [10, 5]) ->
            {ok, 1, [], [{<<"failed">>}]}
        end
    ),
    ?assertEqual({ok, <<"failed">>}, hookpost_db:record_failure(10, 5)),
    ?assert(meck:validate(epgsql)).

record_failure_dead() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, [10, 5]) ->
            {ok, 1, [], [{<<"dead">>}]}
        end
    ),
    ?assertEqual({ok, <<"dead">>}, hookpost_db:record_failure(10, 5)),
    ?assert(meck:validate(epgsql)).

record_failure_not_found() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, [999, 5]) ->
            {ok, 0, [], []}
        end
    ),
    ?assertEqual({error, not_found}, hookpost_db:record_failure(999, 5)),
    ?assert(meck:validate(epgsql)).

record_failure_db_error() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, [1, 5]) ->
            {error, connection_closed}
        end
    ),
    ?assertEqual({error, connection_closed}, hookpost_db:record_failure(1, 5)),
    ?assert(meck:validate(epgsql)).

claim_due_with_rows() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, []) ->
            {ok, 3, [], [{1}, {2}, {3}]}
        end
    ),
    ?assertEqual({ok, [1, 2, 3]}, hookpost_db:claim_due()),
    ?assert(meck:validate(epgsql)).

claim_due_empty() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, []) ->
            {ok, 0, [], []}
        end
    ),
    ?assertEqual({ok, []}, hookpost_db:claim_due()),
    ?assert(meck:validate(epgsql)).

claim_due_db_error() ->
    meck:expect(
        epgsql,
        equery,
        fun(fake_conn, _Sql, []) ->
            {error, timeout}
        end
    ),
    ?assertEqual({error, timeout}, hookpost_db:claim_due()),
    ?assert(meck:validate(epgsql)).
