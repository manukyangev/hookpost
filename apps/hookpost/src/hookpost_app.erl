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
    case hookpost_db_pool:start() of
        ok -> start_services();
        {error, Reason} -> {error, {db_unavailable, Reason}}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    stop
%%          Stop the Cowboy HTTP listener and the database connection pool
%%
stop(_State) ->
    _ = cowboy:stop_listener(hookpost_http),
    hookpost_db_pool:stop().

%% internal functions

%%-----------------------------------------------------------------------------
%%  @doc    start_services
%%          Start the top-level supervisor and Cowboy HTTP listener
%%
-spec start_services() -> {ok, pid()}.

start_services() ->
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
