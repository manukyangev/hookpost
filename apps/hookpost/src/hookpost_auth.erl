%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_auth
%%         Cowboy middleware that authenticates requests using a bearer API key
%%
%%-----------------------------------------------------------------------------

-module(hookpost_auth).
-author(manukyangev).

-behaviour(cowboy_middleware).

-export([execute/2]).

%%-----------------------------------------------------------------------------
%%  @doc    execute
%%          Allow authorized requests to continue or reply with 401
%%
-spec execute(cowboy_req:req(), cowboy_middleware:env()) ->
    {ok, cowboy_req:req(), cowboy_middleware:env()} | {stop, cowboy_req:req()}.

execute(Req, Env) ->
    case authorized(cowboy_req:header(<<"authorization">>, Req)) of
        true ->
            {ok, Req, Env};
        false ->
            Headers = #{
                <<"content-type">> => <<"application/json">>,
                <<"www-authenticate">> => <<"Bearer">>
            },
            Body = json:encode(#{error => <<"unauthorized">>}),
            {stop, cowboy_req:reply(401, Headers, Body, Req)}
    end.

%%-----------------------------------------------------------------------------
%%  @doc    authorized
%%          Check a Bearer authorization header against the configured API key
%%
-spec authorized(binary() | undefined) -> boolean().

authorized(<<"Bearer ", Key/binary>>) ->
    Expected = list_to_binary(hookpost_env:get("API_KEY")),
    Expected =/= <<>> andalso
        crypto:hash_equals(hash(Key), hash(Expected));
authorized(_) ->
    false.

%%-----------------------------------------------------------------------------
%%  @doc    hash
%%          Return the SHA-256 digest of a binary value
%%
-spec hash(binary()) -> binary().

hash(Value) ->
    crypto:hash(sha256, Value).
