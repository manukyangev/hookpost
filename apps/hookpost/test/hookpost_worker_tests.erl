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
    {foreach, fun start/0, fun stop/1, [
        fun failure_is_recorded/0, fun exhausted_is_not_sent/0
    ]}.

start() ->
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(ssl),
    _ = application:load(hookpost),
    ok = meck:new(hookpost_db),
    ok = meck:expect(hookpost_db, record_failure, fun(_, _, _) -> ok end).

stop(_) ->
    meck:unload(hookpost_db),
    ok = application:unload(hookpost).

failure_is_recorded() ->
    poll(1),
    ?assertEqual(1, meck:num_calls(hookpost_db, record_failure, [7, 1, 5])).

exhausted_is_not_sent() ->
    poll(6),
    ?assertEqual(1, meck:num_calls(hookpost_db, record_failure, [7, 6, 5])).

poll(Attempts) ->
    Event = #{
        id => 7,
        url => <<"http://localhost:1/x">>,
        payload => <<"{}">>,
        attempts => Attempts
    },
    ok = meck:expect(hookpost_db, claim_batch, fun(_) -> {ok, [Event]} end),
    {noreply, no_state} = hookpost_worker:handle_info(poll, no_state).
