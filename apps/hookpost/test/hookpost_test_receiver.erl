-module(hookpost_test_receiver).

-export([init/2]).

init(Req0, Status) ->
    Req = cowboy_req:reply(Status, Req0),
    {ok, Req, Status}.
