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
        ok ->
            try
                start_services()
            catch
                Class:Reason:Stack ->
                    ok = hookpost_db_pool:stop(),
                    erlang:raise(Class, Reason, Stack)
            end;
        {error, Error} ->
            {error, {db_unavailable, Error}}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    stop
%%          Stop the Cowboy HTTP listener and the database connection pool
%%
stop(_State) ->
    _ = cowboy:stop_listener(hookpost_http),
    hookpost_db_pool:stop().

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
        #{
            env => #{dispatch => Dispatch},
            middlewares => [cowboy_router, hookpost_auth, cowboy_handler]
        }
    ),
    {ok, Sup}.
