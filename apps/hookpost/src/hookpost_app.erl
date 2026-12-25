%%%-------------------------------------------------------------------
%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_app
%%         OTP application callbacks
%%
%%-----------------------------------------------------------------------------

-module(hookpost_app).
-author(manukyangev).

-behaviour(application).

-export([start/2, stop/1]).

%%-----------------------------------------------------------------------------
%%  @doc    start
%%          Start the top-level supervisor and Cowboy HTTP listener
%%
start(_StartType, _StartArgs) ->
    {ok, Sup} = hookpost_sup:start_link(),
    Dispatch = cowboy_router:compile([
        {'_', [
            {"/events", hookpost_events_handler, create},
            {"/events/:id", [{id, int}], hookpost_events_handler, show}
        ]}
    ]),
    {ok, _} = cowboy:start_clear(
        hookpost_http,
        [{port, hookpost_env:get_integer("HTTP_PORT")}],
        #{env => #{dispatch => Dispatch}}
    ),
    {ok, Sup}.

%%-----------------------------------------------------------------------------
%%  @doc    stop
%%          Stop the Cowboy HTTP listener
%%
stop(_State) ->
    cowboy:stop_listener(hookpost_http).

%% internal functions
