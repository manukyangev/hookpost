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
        ?_assertEqual(<<"failed">>, deliver(<<"http://localhost:8081/fail">>)),
        ?_assertEqual(<<"failed">>, deliver(<<"http://localhost:1/nobody">>))
    ]}.

start() ->
    {ok, _} = application:ensure_all_started(hookpost),
    Routes = [{"/ok", hookpost_test_receiver, 200}, {"/fail", hookpost_test_receiver, 500}],
    Dispatch = cowboy_router:compile([{'_', Routes}]),
    {ok, _} = cowboy:start_clear(test_receiver, [{port, 8081}], #{env => #{dispatch => Dispatch}}),
    ok.

stop(_) ->
    ok = cowboy:stop_listener(test_receiver),
    ok = application:stop(hookpost),
    ok = application:unload(hookpost).

deliver(Url) ->
    {ok, Id} = hookpost_db:insert_event(Url, <<"{}">>),
    ok = hookpost_worker:deliver(Id),
    wait_for_result(Id, 50).

wait_for_result(Id, Retries) when Retries > 0 ->
    case hookpost_db:get_event(Id) of
        {ok, #{status := Status}} when Status =:= <<"delivered">>; Status =:= <<"failed">> ->
            Status;
        _ ->
            timer:sleep(100),
            wait_for_result(Id, Retries - 1)
    end.
