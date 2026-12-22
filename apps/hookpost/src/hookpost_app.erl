%%%-------------------------------------------------------------------
%% @doc hookpost public API
%% @end
%%%-------------------------------------------------------------------

-module(hookpost_app).

-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    hookpost_sup:start_link().

stop(_State) ->
    ok.

%% internal functions
