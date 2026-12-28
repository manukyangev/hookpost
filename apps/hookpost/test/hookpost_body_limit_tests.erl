-module(hookpost_body_limit_tests).
-include_lib("eunit/include/eunit.hrl").

body_limit_test_() ->
    {setup, fun start/0, fun stop/1, fun(Url) ->
        [
            ?_assertEqual(202, post(Url, body(10))),
            ?_assertEqual(413, post(Url, body(500)))
        ]
    end}.

start() ->
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(hookpost),
    ok = supervisor:terminate_child(hookpost_sup, hookpost_worker_sup),
    ok = application:set_env(hookpost, max_body_bytes, 200),
    "http://localhost:" ++ hookpost_env:get("HTTP_PORT") ++ "/events".

stop(_) ->
    ok = application:stop(hookpost),
    ok = application:unload(hookpost).

body(Size) ->
    iolist_to_binary(
        json:encode(#{
            url => <<"http://localhost:1/x">>,
            payload => binary:copy(<<"a">>, Size)
        })
    ).

post(Url, Body) ->
    Key = hookpost_env:get("API_KEY"),
    Headers = [{"authorization", "Bearer " ++ Key}],
    Request = {Url, Headers, "application/json", Body},
    {ok, {{_, Status, _}, _, _}} = httpc:request(post, Request, [], []),
    Status.
