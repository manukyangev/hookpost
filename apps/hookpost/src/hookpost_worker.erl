%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_worker
%%         Asynchronous webhook delivery worker
%%
%%-----------------------------------------------------------------------------

-module(hookpost_worker).
-author(manukyangev).

-include("hookpost_http.hrl").

-behaviour(gen_server).

-export([start_link/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start a hookpost_worker gen_server
%%
start_link() ->
    gen_server:start_link(?MODULE, [], []).

%%-----------------------------------------------------------------------------
%%  @doc    handle_info
%%          Poll for due events, process them, and reschedule when idle
%%
-spec handle_info(term(), no_state) -> {noreply, no_state}.

handle_info(poll, State) ->
    {ok, Size} = application:get_env(hookpost, claim_batch_size),
    case hookpost_db:claim_batch(Size) of
        {ok, []} ->
            wait();
        {ok, Events} ->
            lists:foreach(fun process/1, Events),
            self() ! poll;
        {error, Reason} ->
            logger:error("Claim failed: ~p", [Reason]),
            wait()
    end,
    {noreply, State}.

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize worker state and trigger initial poll
%%
init([]) ->
    self() ! poll,
    {ok, no_state}.

%%-----------------------------------------------------------------------------
%%  @doc    send
%%          Send HTTP POST request to target URL and return delivery status
%%
-spec send(integer(), binary(), binary()) -> binary().

send(Id, Url, Payload) ->
    Headers = [{"x-hookpost-event-id", integer_to_list(Id)}],
    Request = {binary_to_list(Url), Headers, "application/json", Payload},
    HttpOptions = [
        {timeout, 5000},
        {autoredirect, false},
        {ssl, httpc:ssl_verify_host_options(true)}
    ],
    case httpc:request(post, Request, HttpOptions, []) of
        {ok, {{_, Code, _}, _, _}} when
            Code >= ?HTTP_OK, Code < ?HTTP_MULTIPLE_CHOICES
        ->
            <<"delivered">>;
        Other ->
            logger:warning("Delivery of event ~b failed: ~p", [Id, Other]),
            <<"failed">>
    end.

%%-----------------------------------------------------------------------------
%%  @doc    process
%%          Deliver a claimed event and update its status in the database
%%
-spec process(map()) -> ok.

process(#{id := Id, url := Url, payload := Payload, attempts := Attempts}) ->
    {ok, Max} = application:get_env(hookpost, max_attempts),
    Result =
        case
            Attempts =< Max andalso send(Id, Url, Payload) =:= <<"delivered">>
        of
            true -> hookpost_db:mark_delivered(Id, Attempts);
            false -> hookpost_db:record_failure(Id, Attempts, Max)
        end,
    case Result of
        ok ->
            ok;
        {error, Error} ->
            logger:warning("Event ~b not updated: ~p", [Id, Error])
    end.

%%-----------------------------------------------------------------------------
%%  @doc    wait
%%          Schedule the next poll message after worker_poll_interval_ms
%%
-spec wait() -> ok.

wait() ->
    {ok, Interval} = application:get_env(hookpost, worker_poll_interval_ms),
    _ = erlang:send_after(Interval, self(), poll),
    ok.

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
handle_cast(_Request, State) ->
    {noreply, State}.
