%%%-------------------------------------------------------------------
%% @doc hookpost public API
%% @end
%%%-------------------------------------------------------------------

-module(hookpost_app).

-behaviour(application).

-export([start/2, stop/1]).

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

stop(_State) ->
    cowboy:stop_listener(hookpost_http).

%% internal functions
