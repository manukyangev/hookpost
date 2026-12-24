%%%-------------------------------------------------------------------
%% @doc hookpost public API
%% @end
%%%-------------------------------------------------------------------

-module(hookpost_app).

-behaviour(application).

-export([start/2, stop/1]).

%%-----------------------------------------------------------------------------
%%  @doc    start
%%          Start the top-level supervisor and Cowboy HTTP listener
%%
start(_StartType, _StartArgs) ->
    hookpost_sup:start_link().

%%-----------------------------------------------------------------------------
%%  @doc    stop
%%          Stop the Cowboy HTTP listener
%%
stop(_State) ->
    ok.

%% internal functions
