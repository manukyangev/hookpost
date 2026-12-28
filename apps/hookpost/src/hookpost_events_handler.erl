%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_events_handler
%%         HTTP handler for creating webhook events
%%
%%-----------------------------------------------------------------------------

-module(hookpost_events_handler).
-author(manukyangev).

-include("hookpost_http.hrl").

-export([init/2]).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Cowboy HTTP handler entrypoint; dispatch by action and method
%%
-spec init(cowboy_req:req(), create | show) ->
    {ok, cowboy_req:req(), create | show}.

init(Req0, Action) ->
    Req = handle(Action, cowboy_req:method(Req0), Req0),
    {ok, Req, Action}.

%%-----------------------------------------------------------------------------
%%  @doc    handle
%%          Route POST /events and GET /events/:id requests
%%
-spec handle(create | show, binary(), cowboy_req:req()) -> cowboy_req:req().

handle(create, <<"POST">>, Req0) ->
    {ok, Max} = application:get_env(hookpost, max_body_bytes),
    case cowboy_req:read_body(Req0, #{length => Max}) of
        {ok, Body, Req} when byte_size(Body) =< Max ->
            create(Body, Req);
        {_, _, Req} ->
            reply(
                ?HTTP_PAYLOAD_TOO_LARGE, #{error => <<"body too large">>}, Req
            )
    end;
handle(show, <<"GET">>, Req) ->
    case hookpost_db:get_event(cowboy_req:binding(id, Req)) of
        {ok, #{payload := Payload} = Event} ->
            reply(?HTTP_OK, Event#{payload := json:decode(Payload)}, Req);
        {error, not_found} ->
            reply(?HTTP_NOT_FOUND, #{error => <<"not found">>}, Req);
        {error, _} ->
            reply(
                ?HTTP_INTERNAL_SERVER_ERROR,
                #{error => <<"internal error">>},
                Req
            )
    end;
handle(_, _, Req) ->
    reply(?HTTP_METHOD_NOT_ALLOWED, #{error => <<"method not allowed">>}, Req).

%%-----------------------------------------------------------------------------
%%  @doc    create
%%          Validate and persist an incoming event creation request
%%
-spec create(binary(), cowboy_req:req()) -> cowboy_req:req().

create(Body, Req) ->
    try json:decode(Body) of
        #{<<"url">> := Url, <<"payload">> := Payload} when is_binary(Url) ->
            Json = iolist_to_binary(json:encode(Payload)),
            case hookpost_db:insert_event(Url, Json) of
                {ok, Id} ->
                    reply(?HTTP_ACCEPTED, #{id => Id}, Req);
                {error, _} ->
                    reply(
                        ?HTTP_INTERNAL_SERVER_ERROR,
                        #{error => <<"internal error">>},
                        Req
                    )
            end;
        _ ->
            reply(
                ?HTTP_BAD_REQUEST,
                #{error => <<"url and payload are required">>},
                Req
            )
    catch
        error:_ -> reply(?HTTP_BAD_REQUEST, #{error => <<"invalid JSON">>}, Req)
    end.

%%-----------------------------------------------------------------------------
%%  @doc    reply
%%          Encode response body as JSON and send HTTP reply
%%
-spec reply(pos_integer(), map(), cowboy_req:req()) -> cowboy_req:req().

reply(Status, Body, Req) ->
    Headers = #{<<"content-type">> => <<"application/json">>},
    cowboy_req:reply(Status, Headers, json:encode(Body), Req).
