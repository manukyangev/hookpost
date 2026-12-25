%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_worker
%%         Asynchronous webhook delivery worker
%%
%%-----------------------------------------------------------------------------

-module(hookpost_worker).
-author(manukyangev).

-behaviour(gen_server).

-export([start_link/0, deliver/1]).
-export([init/1, handle_call/3, handle_cast/2]).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start the hookpost_worker gen_server locally
%%
start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

%%-----------------------------------------------------------------------------
%%  @doc    deliver
%%          Enqueue asynchronous webhook delivery for event ID
%%
-spec deliver(integer()) -> ok.

deliver(Id) ->
    gen_server:cast(?MODULE, {deliver, Id}).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize worker state
%%
init([]) ->
    {ok, no_state}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_call
%%          Handle synchronous calls (no-op)
%%
handle_call(_Request, _From, State) ->
    {reply, ok, State}.

%%-----------------------------------------------------------------------------
%%  @doc    handle_cast
%%          Deliver webhook event and update its status in the database
%%
handle_cast({deliver, Id}, State) ->
    {ok, #{url := Url, payload := Payload}} = hookpost_db:get_event(Id),
    ok = hookpost_db:set_status(Id, <<"running">>),
    case send(Id, Url, Payload) of
        <<"delivered">> ->
            ok = hookpost_db:set_status(Id, <<"delivered">>);
        <<"failed">> ->
            MaxAttempts = application:get_env(hookpost, max_attempts, 5),
            {ok, _Status} = hookpost_db:record_failure(Id, MaxAttempts),
            ok
    end,
    {noreply, State}.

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
        {ok, {{_, Code, _}, _, _}} when Code >= 200, Code < 300 ->
            <<"delivered">>;
        Other ->
            logger:warning("Delivery of event ~b failed: ~p", [Id, Other]),
            <<"failed">>
    end.
