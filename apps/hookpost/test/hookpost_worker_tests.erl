%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_worker_tests
%%         Tests for asynchronous webhook delivery
%%
%%-----------------------------------------------------------------------------

-module(hookpost_worker_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

worker_test_() ->
    {foreach, fun setup/0, fun cleanup/1, [
        {"deliver marks event delivered on 2xx response", fun deliver_success_2xx/0},
        {"deliver records failure on 5xx response", fun deliver_failure_5xx/0},
        {"deliver records failure on connection error", fun deliver_failure_network_error/0},
        {"handle_call returns ok", fun handle_call_noop/0}
    ]}.

setup() ->
    meck:new(hookpost_db, [non_strict]),
    meck:new(httpc, [non_strict]),
    ok.

cleanup(ok) ->
    meck:unload(httpc),
    meck:unload(hookpost_db),
    ok.

deliver_success_2xx() ->
    meck:expect(
        hookpost_db,
        get_event,
        fun(7) -> {ok, #{url => <<"https://example.com/hook">>, payload => <<"{}">>}} end
    ),
    meck:expect(hookpost_db, set_status, fun(7, _) -> ok end),
    meck:expect(httpc, ssl_verify_host_options, fun(true) -> [] end),
    meck:expect(
        httpc,
        request,
        fun(post, _, _, _) -> {ok, {{"HTTP/1.1", 204, "No Content"}, [], ""}} end
    ),
    ?assertEqual({noreply, no_state}, hookpost_worker:handle_cast({deliver, 7}, no_state)),
    ?assertEqual(1, meck:num_calls(hookpost_db, set_status, [7, <<"running">>])),
    ?assertEqual(1, meck:num_calls(hookpost_db, set_status, [7, <<"delivered">>])),
    ?assert(meck:validate(hookpost_db)),
    ?assert(meck:validate(httpc)).

deliver_failure_5xx() ->
    meck:expect(
        hookpost_db,
        get_event,
        fun(8) -> {ok, #{url => <<"https://example.com/hook">>, payload => <<"{}">>}} end
    ),
    meck:expect(hookpost_db, set_status, fun(8, <<"running">>) -> ok end),
    meck:expect(hookpost_db, record_failure, fun(8, 5) -> {ok, <<"failed">>} end),
    meck:expect(httpc, ssl_verify_host_options, fun(true) -> [] end),
    meck:expect(
        httpc,
        request,
        fun(post, _, _, _) -> {ok, {{"HTTP/1.1", 500, "Internal Server Error"}, [], ""}} end
    ),
    ?assertEqual({noreply, no_state}, hookpost_worker:handle_cast({deliver, 8}, no_state)),
    ?assertEqual(1, meck:num_calls(hookpost_db, set_status, [8, <<"running">>])),
    ?assertEqual(1, meck:num_calls(hookpost_db, record_failure, [8, 5])),
    ?assert(meck:validate(hookpost_db)),
    ?assert(meck:validate(httpc)).

deliver_failure_network_error() ->
    meck:expect(
        hookpost_db,
        get_event,
        fun(9) -> {ok, #{url => <<"https://example.com/hook">>, payload => <<"{}">>}} end
    ),
    meck:expect(hookpost_db, set_status, fun(9, <<"running">>) -> ok end),
    meck:expect(hookpost_db, record_failure, fun(9, 5) -> {ok, <<"dead">>} end),
    meck:expect(httpc, ssl_verify_host_options, fun(true) -> [] end),
    meck:expect(
        httpc,
        request,
        fun(post, _, _, _) -> {error, econnrefused} end
    ),
    ?assertEqual({noreply, no_state}, hookpost_worker:handle_cast({deliver, 9}, no_state)),
    ?assertEqual(1, meck:num_calls(hookpost_db, record_failure, [9, 5])),
    ?assert(meck:validate(hookpost_db)),
    ?assert(meck:validate(httpc)).

handle_call_noop() ->
    ?assertEqual({reply, ok, no_state}, hookpost_worker:handle_call(ping, self(), no_state)).
