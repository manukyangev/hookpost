%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_delivery_tests
%%         End-to-end webhook delivery tests
%%
%%-----------------------------------------------------------------------------

-module(hookpost_delivery_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

delivery_test_() ->
    {setup, fun start/0, fun stop/1, [
        ?_assertEqual(<<"delivered">>, deliver(<<"http://localhost:8081/ok">>)),
        ?_assertEqual(<<"dead">>, deliver(<<"http://localhost:8081/fail">>)),
        ?_assertEqual(<<"dead">>, deliver(<<"http://localhost:1/nobody">>))
    ]}.

start() ->
    _ = application:load(hookpost),
    ok = application:set_env(hookpost, max_attempts, 1),
    ok = application:set_env(hookpost, worker_poll_interval_ms, 50),
    {ok, _} = application:ensure_all_started(hookpost),
    {ok, _, _} = hookpost_db_pool:with_conn(fun(C) ->
        epgsql:squery(C, "TRUNCATE events")
    end),
    Routes = [
        {"/ok", hookpost_test_receiver, 200},
        {"/fail", hookpost_test_receiver, 500}
    ],
    Dispatch = cowboy_router:compile([{'_', Routes}]),
    {ok, _} = cowboy:start_clear(test_receiver, [{port, 8081}], #{
        env => #{dispatch => Dispatch}
    }),
    ok.

stop(_) ->
    ok = cowboy:stop_listener(test_receiver),
    ok = application:stop(hookpost),
    ok = application:unload(hookpost).

deliver(Url) ->
    {ok, Id} = hookpost_db:insert_event(Url, <<"{}">>),
    wait_for_result(Id, 100).

wait_for_result(Id, Retries) when Retries > 0 ->
    case hookpost_db:get_event(Id) of
        {ok, #{status := S}} when S =:= <<"delivered">>; S =:= <<"dead">> ->
            S;
        _ ->
            timer:sleep(100),
            wait_for_result(Id, Retries - 1)
    end.
