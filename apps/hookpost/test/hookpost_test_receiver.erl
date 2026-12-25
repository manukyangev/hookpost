%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_test_receiver
%%         HTTP receiver used by delivery tests
%%
%%-----------------------------------------------------------------------------

-module(hookpost_test_receiver).
-author(manukyangev).

-export([init/2]).

init(Req0, Status) ->
    Req = cowboy_req:reply(Status, Req0),
    {ok, Req, Status}.
