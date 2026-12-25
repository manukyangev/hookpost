%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_retrier_tests
%%         Tests for webhook retry scheduling
%%
%%-----------------------------------------------------------------------------

-module(hookpost_retrier_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

retrier_test_() ->
    {foreach, fun setup/0, fun cleanup/1, [
        {"tick claims due events and enqueues delivery", fun tick_delivers_due_events/0},
        {"tick with no due events does not call deliver", fun tick_empty_due_events/0},
        {"tick crashes when claim_due returns error", fun tick_claim_error/0},
        {"handle_call returns ok", fun handle_call_noop/0},
        {"handle_cast returns noreply", fun handle_cast_noop/0}
    ]}.

setup() ->
    meck:new(hookpost_db, [non_strict]),
    meck:new(hookpost_worker, [non_strict]),
    ok.

cleanup(ok) ->
    meck:unload(hookpost_worker),
    meck:unload(hookpost_db),
    ok.

tick_delivers_due_events() ->
    meck:expect(hookpost_db, claim_due, fun() -> {ok, [10, 20]} end),
    meck:expect(hookpost_worker, deliver, fun(_) -> ok end),
    ?assertEqual({noreply, no_state}, hookpost_retrier:handle_info(tick, no_state)),
    ?assertEqual(1, meck:num_calls(hookpost_worker, deliver, [10])),
    ?assertEqual(1, meck:num_calls(hookpost_worker, deliver, [20])),
    ?assert(meck:validate(hookpost_db)),
    ?assert(meck:validate(hookpost_worker)).

tick_empty_due_events() ->
    meck:expect(hookpost_db, claim_due, fun() -> {ok, []} end),
    meck:expect(hookpost_worker, deliver, fun(_) -> ok end),
    ?assertEqual({noreply, no_state}, hookpost_retrier:handle_info(tick, no_state)),
    ?assertEqual(0, meck:num_calls(hookpost_worker, deliver, ['_'])),
    ?assert(meck:validate(hookpost_db)),
    ?assert(meck:validate(hookpost_worker)).

tick_claim_error() ->
    meck:expect(hookpost_db, claim_due, fun() -> {error, db_down} end),
    ?assertError({badmatch, {error, db_down}}, hookpost_retrier:handle_info(tick, no_state)),
    ?assert(meck:validate(hookpost_db)).

handle_call_noop() ->
    ?assertEqual({reply, ok, no_state}, hookpost_retrier:handle_call(ping, self(), no_state)).

handle_cast_noop() ->
    ?assertEqual({noreply, no_state}, hookpost_retrier:handle_cast(ping, no_state)).
