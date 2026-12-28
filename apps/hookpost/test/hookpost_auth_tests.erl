-module(hookpost_auth_tests).
-include_lib("eunit/include/eunit.hrl").

auth_test_() ->
    {setup, fun start/0, fun stop/1, fun(Url) ->
        Valid = "Bearer " ++ hookpost_env:get("API_KEY"),
        [
            ?_assertEqual(401, post(Url, [])),
            ?_assertEqual(401, post(Url, auth("Bearer wrong"))),
            ?_assertEqual(401, post(Url, auth("Basic abc"))),
            ?_assertEqual(202, post(Url, auth(Valid)))
        ]
    end}.

start() ->
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(hookpost),
    ok = supervisor:terminate_child(hookpost_sup, hookpost_worker_sup),
    "http://localhost:" ++ hookpost_env:get("HTTP_PORT") ++ "/events".

stop(_) ->
    ok = application:stop(hookpost),
    ok = application:unload(hookpost).

auth(Value) ->
    [{"authorization", Value}].

post(Url, Headers) ->
    Body = <<"{\"url\":\"http://localhost:1/x\",\"payload\":{}}">>,
    Request = {Url, Headers, "application/json", Body},
    {ok, {{_, Status, _}, _, _}} = httpc:request(post, Request, [], []),
    Status.
