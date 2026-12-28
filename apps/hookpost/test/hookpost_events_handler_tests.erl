%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_events_handler_tests
%%         Tests for the webhook events HTTP handler
%%
%%-----------------------------------------------------------------------------

-module(hookpost_events_handler_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

events_handler_test_() ->
    {foreach, fun setup/0, fun cleanup/1, [
        {"POST /events creates event and returns 202", fun create_success/0},
        {"POST /events returns 400 on empty body", fun create_empty_body/0},
        {"POST /events returns 400 on invalid JSON", fun create_invalid_json/0},
        {"POST /events returns 400 on non-object JSON",
            fun create_non_object_json/0},
        {"POST /events returns 400 when url or payload is missing",
            fun create_missing_fields/0},
        {"POST /events returns 400 when url is not a binary",
            fun create_non_binary_url/0},
        {"POST /events returns 400 when url is null", fun create_null_url/0},
        {"POST /events returns 413 when body is too large",
            fun create_body_too_large/0},
        {"POST /events returns 500 on db error", fun create_db_error/0},
        {"GET /events returns 405 method not allowed",
            fun create_method_not_allowed/0},
        {"DELETE /events returns 405 method not allowed",
            fun create_delete_method_not_allowed/0},
        {"GET /events/:id returns 200 with decoded payload",
            fun show_success/0},
        {"GET /events/:id returns 404 when not found", fun show_not_found/0},
        {"GET /events/:id returns 500 on db error", fun show_db_error/0},
        {"GET /events/:id fails on corrupted stored JSON payload",
            fun show_corrupted_payload/0},
        {"POST /events/:id returns 405 method not allowed",
            fun show_method_not_allowed/0}
    ]}.

setup() ->
    _ = application:load(hookpost),
    meck:new(cowboy_req, [non_strict]),
    meck:new(hookpost_db, [non_strict]),
    ok.

cleanup(ok) ->
    meck:unload(hookpost_db),
    meck:unload(cowboy_req),
    _ = application:unload(hookpost),
    ok.

mock_reply() ->
    meck:expect(
        cowboy_req,
        reply,
        fun(Status, Headers, Body, Req) ->
            Req#{
                reply_status => Status,
                reply_headers => Headers,
                reply_body => json:decode(iolist_to_binary(Body))
            }
        end
    ).

create_success() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(
        cowboy_req,
        read_body,
        fun(R, _Opts) ->
            Body = <<
                "{\"url\":\"https://example.com/hook\","
                "\"payload\":{\"a\":1}}"
            >>,
            {ok, Body, R}
        end
    ),
    meck:expect(
        hookpost_db,
        insert_event,
        fun(<<"https://example.com/hook">>, <<"{\"a\":1}">>) -> {ok, 123} end
    ),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(202, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"content-type">> => <<"application/json">>},
        maps:get(reply_headers, ReplyReq)
    ),
    ?assertEqual(#{<<"id">> => 123}, maps:get(reply_body, ReplyReq)),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

create_empty_body() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(cowboy_req, read_body, fun(R, _Opts) -> {ok, <<>>, R} end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"invalid JSON">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_invalid_json() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(cowboy_req, read_body, fun(R, _Opts) ->
        {ok, <<"{bad json">>, R}
    end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"invalid JSON">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_non_object_json() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(cowboy_req, read_body, fun(R, _Opts) ->
        {ok, <<"[1, 2, 3]">>, R}
    end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"url and payload are required">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_missing_fields() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(
        cowboy_req,
        read_body,
        fun(R, _Opts) ->
            {ok, <<"{\"url\":\"https://example.com/hook\"}">>, R}
        end
    ),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"url and payload are required">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_non_binary_url() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(
        cowboy_req,
        read_body,
        fun(R, _Opts) -> {ok, <<"{\"url\":123,\"payload\":{\"a\":1}}">>, R} end
    ),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"url and payload are required">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_null_url() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(
        cowboy_req,
        read_body,
        fun(R, _Opts) -> {ok, <<"{\"url\":null,\"payload\":{\"a\":1}}">>, R} end
    ),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(400, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"url and payload are required">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_body_too_large() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(cowboy_req, read_body, fun(R, _Opts) ->
        {more, <<"chunk">>, R}
    end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(413, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"body too large">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_db_error() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    meck:expect(
        cowboy_req,
        read_body,
        fun(R, _Opts) ->
            Body = <<
                "{\"url\":\"https://example.com/hook\","
                "\"payload\":{\"a\":1}}"
            >>,
            {ok, Body, R}
        end
    ),
    meck:expect(hookpost_db, insert_event, fun(_, _) -> {error, db_down} end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(500, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"internal error">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

create_method_not_allowed() ->
    Req0 = #{method => <<"GET">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"GET">> end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(405, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"method not allowed">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

create_delete_method_not_allowed() ->
    Req0 = #{method => <<"DELETE">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"DELETE">> end),
    mock_reply(),
    {ok, ReplyReq, create} = hookpost_events_handler:init(Req0, create),
    ?assertEqual(405, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"method not allowed">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).

show_success() ->
    Req0 = #{method => <<"GET">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"GET">> end),
    meck:expect(cowboy_req, binding, fun(id, _) -> 42 end),
    meck:expect(
        hookpost_db,
        get_event,
        fun(42) ->
            {ok, #{
                id => 42,
                url => <<"https://example.com/hook">>,
                payload => <<"{\"event\":\"ping\"}">>,
                status => <<"pending">>
            }}
        end
    ),
    mock_reply(),
    {ok, ReplyReq, show} = hookpost_events_handler:init(Req0, show),
    ?assertEqual(200, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"content-type">> => <<"application/json">>},
        maps:get(reply_headers, ReplyReq)
    ),
    ?assertEqual(
        #{
            <<"id">> => 42,
            <<"url">> => <<"https://example.com/hook">>,
            <<"payload">> => #{<<"event">> => <<"ping">>},
            <<"status">> => <<"pending">>
        },
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

show_not_found() ->
    Req0 = #{method => <<"GET">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"GET">> end),
    meck:expect(cowboy_req, binding, fun(id, _) -> 999 end),
    meck:expect(hookpost_db, get_event, fun(999) -> {error, not_found} end),
    mock_reply(),
    {ok, ReplyReq, show} = hookpost_events_handler:init(Req0, show),
    ?assertEqual(404, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"not found">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

show_db_error() ->
    Req0 = #{method => <<"GET">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"GET">> end),
    meck:expect(cowboy_req, binding, fun(id, _) -> 1 end),
    meck:expect(hookpost_db, get_event, fun(1) -> {error, timeout} end),
    mock_reply(),
    {ok, ReplyReq, show} = hookpost_events_handler:init(Req0, show),
    ?assertEqual(500, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"internal error">>}, maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

show_corrupted_payload() ->
    Req0 = #{method => <<"GET">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"GET">> end),
    meck:expect(cowboy_req, binding, fun(id, _) -> 7 end),
    meck:expect(
        hookpost_db,
        get_event,
        fun(7) ->
            {ok, #{
                id => 7,
                url => <<"https://example.com/hook">>,
                payload => <<"{corrupted">>,
                status => <<"pending">>
            }}
        end
    ),
    ?assertError(_, hookpost_events_handler:init(Req0, show)),
    ?assert(meck:validate(cowboy_req)),
    ?assert(meck:validate(hookpost_db)).

show_method_not_allowed() ->
    Req0 = #{method => <<"POST">>},
    meck:expect(cowboy_req, method, fun(_) -> <<"POST">> end),
    mock_reply(),
    {ok, ReplyReq, show} = hookpost_events_handler:init(Req0, show),
    ?assertEqual(405, maps:get(reply_status, ReplyReq)),
    ?assertEqual(
        #{<<"error">> => <<"method not allowed">>},
        maps:get(reply_body, ReplyReq)
    ),
    ?assert(meck:validate(cowboy_req)).
