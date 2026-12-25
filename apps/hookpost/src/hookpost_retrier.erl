%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_retrier
%%         Schedules retries for failed webhook events
%%
%%-----------------------------------------------------------------------------

-module(hookpost_retrier).
-author(manukyangev).

-behaviour(gen_server).

-export([start_link/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start the hookpost_retrier gen_server locally
%%
start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize retrier state and schedule first poll tick
%%
init([]) ->
    schedule(),
    {ok, no_state}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_info
%%          Poll due failed events on tick, enqueue delivery, and reschedule
%%
handle_info(tick, State) ->
    {ok, Ids} = hookpost_db:claim_due(),
    lists:foreach(fun hookpost_worker:deliver/1, Ids),
    schedule(),
    {noreply, State}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_call
%%          Handle synchronous calls (no-op)
%%
handle_call(_Request, _From, State) ->
    {reply, ok, State}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_cast
%%          Handle asynchronous cast messages (no-op)
%%
handle_cast(_Msg, State) ->
    {noreply, State}.

%%-----------------------------------------------------------------------------
%%  @doc    schedule
%%          Schedule next tick message after 1 second
%%
schedule() ->
    _ = erlang:send_after(1000, self(), tick),
    ok.
