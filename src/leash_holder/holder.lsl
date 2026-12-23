// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Leash Holder  -  holder.lsl
//
//  Goes in a leash handle, worn by the person who holds the leash. Also
//  works in handles someone else made.
//
//    Leash point  tells collars nearby to draw the leash to this object, by
//                 the messages OpenCollar uses. The leash ends at the part
//                 with "$leash_point" in its description, or else at the
//                 part this script is in.
//
//    Follow       when the holder goes to another region, the collar gets
//                 told where, and teleports its wearer there (leash_tp.lsl).
//
//  The holder and the collar send each other a web address. That's the only
//  way to talk between regions, and the address changes in every region, so
//  both send their new one after a move.
//
//  Every leash has its own secret, and a message without it doesn't count.
//  The HUD has to be made by the same avatar as this script, so nobody can
//  use a fake one to find out where the holder is.
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  POINT_TAG   = "$leash_point";
float   ARRIVE_WAIT = 2.0;    // seconds in a new region before the collars hear about it
integer MAX_COLLARS = 8;      // that can follow at once
integer TELL_OWNER  = TRUE;   // FALSE = no messages about collars
integer FREE_MEMORY = 16000;  // bytes to keep free. Use more after a "Stack-Heap Collision"

integer HANDLE_CHANNEL  = -8888;      // OpenCollar's channel for leash handles
float   HANDLE_INTERVAL = 5.0;        // seconds between "handle ok" messages
integer HOLDER_CHANNEL  = -48120127;  // the same as in leash_tp.lsl

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

list    g_collars;                 // [secret, web address, wearer, ...]
list    g_requests;                // web messages without an answer yet: [request, secret, ...]
integer g_leash_link = LINK_THIS;  // the part the leash ends at

// The web address
string g_own_url;  // "" = none yet
key    g_url_request;

// Listeners
integer g_collar_listener;
integer g_handle_listener;

// When to do something (llGetTime), 0.0 = nothing to do
float g_handle_time;
float g_call_time;       // tell the collars where the holder is
float g_url_retry_time;  // ask for a web address again
float g_arrive_time;     // when the holder came to this region

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The object is called ":" for a moment, so a message starts with that.
send_message(string msg)
{
    string own_name = llGetObjectName();
    llSetObjectName(":");
    llOwnerSay(msg);
    llSetObjectName(own_name);
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_collar_message(string msg)
{
    if (TELL_OWNER) send_message(msg);
}

string get_name_link(key id)
{
    return "secondlife:///app/agent/" + (string)id + "/about";
}

// TRUE when the HUD was made by the same avatar as this script.
integer is_real_hud(key id)
{
    key maker = llList2Key(llGetObjectDetails(id, [OBJECT_CREATOR]), 0);
    return ((maker == llGetInventoryCreator(llGetScriptName())) || (maker == llGetCreator()));
}

set_memory_limit()
{
    // Memory use is only counted once every frame
    llSleep(0.2);
    integer memory_limit = llGetUsedMemory() + FREE_MEMORY;
    if (memory_limit > 65536) memory_limit = 65536;
    llSetMemoryLimit(memory_limit);
}

// Runs the timer for whatever comes first.
update_timer()
{
    if (!llGetAttached())
    {
        llSetTimerEvent(0.0);
        return;
    }

    float next_time = g_handle_time;
    if (g_call_time > 0.0 && g_call_time < next_time) next_time = g_call_time;
    if (g_url_retry_time > 0.0 && g_url_retry_time < next_time) next_time = g_url_retry_time;
    float wait_time = next_time - llGetTime();
    if (wait_time < 0.1) wait_time = 0.1;
    llSetTimerEvent(wait_time);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH POINT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Backwards, so the first part with the tag counts. FALSE when there is none.
integer find_leash_point()
{
    g_leash_link = LINK_THIS;
    integer link = llGetNumberOfPrims();
    integer first_link = (link > 1);
    if (!first_link) link = 0;

    while (link >= first_link)
    {
        if (llSubStringIndex(llList2String(llGetLinkPrimitiveParams(link, [PRIM_DESC]), 0), POINT_TAG) != -1)
        {
            g_leash_link = link;
        }

        --link;
    }

    return (g_leash_link != LINK_THIS);
}

string get_point_message()
{
    return (string)llGetOwner() + "|LMV2|ReplyPoint|handle|" + (string)llGetLinkKey(g_leash_link);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// COLLARS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// -1 = not one of ours.
integer find_collar(string secret)
{
    integer index = llListFindList(g_collars, [secret]);
    if (index % 3 != 0) return -1;

    return index;
}

// TRUE for a new one.
integer link_collar(string secret, string url, key wearer)
{
    integer index = find_collar(secret);
    if (index != -1)
    {
        g_collars = llListReplaceList(g_collars, [url], index + 1, index + 1);
        return FALSE;
    }

    // A new leash on the same person replaces the old one
    index = llListFindList(g_collars, [wearer]);
    if (index != -1) g_collars = llDeleteSubList(g_collars, index - 2, index);
    if (llGetListLength(g_collars) >= MAX_COLLARS * 3) g_collars = llDeleteSubList(g_collars, 0, 2);
    g_collars += [secret, url, wearer];

    return TRUE;
}

// Tells every collar to come here.
call_collars()
{
    g_call_time = 0.0;
    integer count = llGetListLength(g_collars);
    if (count == 0) return;
    string place = find_free_spot();
    integer i;
    for (i = 0; i < count; i += 3)
    {
        string secret = llList2String(g_collars, i);
        string url = llList2String(g_collars, i + 1);
        if (url != "") send_http(url, "tp|" + secret + "|" + place + "|" + g_own_url, secret);
    }
}

send_url_to_collars()
{
    integer count = llGetListLength(g_collars);
    integer i;
    for (i = 0; i < count; i += 3)
    {
        string secret = llList2String(g_collars, i);
        string url = llList2String(g_collars, i + 1);
        if (url != "") send_http(url, "hi|" + secret + "|" + g_own_url, secret);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WEB ADDRESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

request_url()
{
    if (g_own_url != "") llReleaseURL(g_own_url);
    g_own_url = "";
    g_url_retry_time = 0.0;
    g_url_request = llRequestURL();
}

key send_http(string url, string body, string secret)
{
    key request = llHTTPRequest(url, [HTTP_METHOD, "POST", HTTP_MIMETYPE, "text/plain;charset=utf-8"], body);
    g_requests += [request, secret];

    // Every message gets an answer, so this list should stay short
    if (llGetListLength(g_requests) > 40) g_requests = llDeleteSubList(g_requests, 0, 1);

    return request;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WHERE THE HOLDER IS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// People don't count.
integer is_path_clear(vector from, vector to)
{
    return (llList2Integer(
        llCastRay(from, to, [RC_REJECT_TYPES, RC_REJECT_AGENTS, RC_MAX_HITS, 1]), -1
    ) == 0);
}

// "place on the world map|how the land handles teleports". A free spot with a floor, about a metre from
// the holder, or the holder's own.
string find_free_spot()
{
    list details = llGetObjectDetails(llGetOwner(), [OBJECT_POS, OBJECT_ROT]);
    vector position = llList2Vector(details, 0);
    rotation direction = llList2Rot(details, 1);
    vector spot = position;
    list offsets = [
        <-1.0, 0.0, 0.0>,
        <0.0, 1.0, 0.0>,
        <0.0, -1.0, 0.0>,
        <1.0, 0.0, 0.0>
    ];
    integer i;

    for (i = 0; i < 4; ++i)
    {
        vector place = position + llList2Vector(offsets, i) * direction;
        if (is_path_clear(position, place) && !is_path_clear(place, place - <0.0, 0.0, 3.0>))
        {
            spot = place;
            i = 4;
        }
    }

    integer routing = llList2Integer(llGetParcelDetails(spot, [PARCEL_DETAILS_TP_ROUTING]), 0);

    return (string)(llGetRegionCorner() + spot) + "|" + (string)routing;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ARRIVING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// After wearing it, a login, or a new region.
look_for_collars()
{
    llListenRemove(g_collar_listener);
    llListenRemove(g_handle_listener);
    g_collar_listener = llListen(HOLDER_CHANNEL, "", NULL_KEY, "");
    g_handle_listener = llListen(HANDLE_CHANNEL, "", NULL_KEY, (string)llGetOwner() + "handle");
    find_leash_point();
    request_url();

    // Collars that are here already send their address
    llRegionSay(HOLDER_CHANNEL, "hello");
    g_handle_time = llGetTime();

    if (g_collars != [])
    {
        g_arrive_time = llGetTime();
        g_call_time = g_arrive_time + ARRIVE_WAIT;
    }

    update_timer();
    set_memory_limit();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        if (llGetAttached())
        {
            look_for_collars();
        }
        else if (find_leash_point())
        {
            send_message("Wear me to hold a leash. Leash point: " + llGetLinkName(g_leash_link) + ".");
        }
        else
        {
            send_message(
                "Wear me to hold a leash. No leash point found: put " + POINT_TAG +
                    " in a prim's description."
            );
        }
    }

    attach(key id)
    {
        if (id != NULL_KEY)
        {
            look_for_collars();
        }
        else
        {
            llRegionSay(HANDLE_CHANNEL, (string)llGetOwner() + "handle detached");
            llSetTimerEvent(0.0);
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            if (g_own_url != "") llReleaseURL(g_own_url);
            llResetScript();
        }

        if (change & (CHANGED_REGION | CHANGED_REGION_START)) look_for_collars();
    }

    timer()
    {
        float now = llGetTime();
        if (now >= g_handle_time)
        {
            llRegionSay(HANDLE_CHANNEL, get_point_message());
            llRegionSay(HANDLE_CHANNEL, (string)llGetOwner() + "handle ok");
            g_handle_time = now + HANDLE_INTERVAL;
        }

        if (g_url_retry_time > 0.0 && now >= g_url_retry_time) request_url();

        if (g_call_time > 0.0 && now >= g_call_time)
        {
            // Wait for our own address first, or the collars can't answer later
            if (g_own_url != "" || now - g_arrive_time > 10.0) call_collars();
            else g_call_time = now + 1.0;
        }

        update_timer();
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == HANDLE_CHANNEL)
        {
            // A collar asks if the handle is still here. It isn't when it was just taken off
            if (!llGetAttached()) return;
            llRegionSayTo(id, HANDLE_CHANNEL, get_point_message());
            llRegionSayTo(id, HANDLE_CHANNEL, (string)llGetOwner() + "handle ok");
            return;
        }

        list parts = llParseStringKeepNulls(msg, ["|"], []);
        string what = llList2String(parts, 0);
        string secret = llList2String(parts, 1);

        // collar|secret|its address
        if (what == "collar" && secret != "")
        {
            if (!is_real_hud(id)) return;
            key wearer = llGetOwnerKey(id);
            if (link_collar(secret, llList2String(parts, 2), wearer))
            {
                send_collar_message(
                    get_name_link(wearer) +
                        "'s collar is linked: they'll follow you to other regions while you hold their leash."
                );
            }

            if (g_own_url != "")
            {
                send_http(llList2String(parts, 2), "hi|" + secret + "|" + g_own_url, secret);
            }
        }
        else if (what == "bye")
        {
            // bye|secret
            integer index = find_collar(secret);
            if (index != -1) g_collars = llDeleteSubList(g_collars, index, index + 2);
        }
    }

    http_request(key request_id, string method, string body)
    {
        if (method == URL_REQUEST_GRANTED)
        {
            if (request_id != g_url_request)
            {
                llReleaseURL(body);
                return;
            }

            g_own_url = body;

            // The collars get the address with the next call
            if (g_call_time == 0.0) send_url_to_collars();
            return;
        }

        if (method == URL_REQUEST_DENIED)
        {
            if (request_id == g_url_request)
            {
                g_url_request = NULL_KEY;
                g_url_retry_time = llGetTime() + 60.0;
                update_timer();
            }

            return;
        }

        // Only a collar we know, sent by its own wearer
        list parts = llParseStringKeepNulls(body, ["|"], []);
        string what = llList2String(parts, 0);
        integer index = find_collar(llList2String(parts, 1));

        if (method != "POST" ||
            index == -1 ||
            llGetHTTPHeader(request_id, "x-secondlife-owner-key") != (string)llList2Key(g_collars, index + 2))
        {
            llHTTPResponse(request_id, 403, "no");
            return;
        }

        if (what == "collar")
        {
            // collar|secret|its new address
            g_collars = llListReplaceList(g_collars, [llList2String(parts, 2)], index + 1, index + 1);
            llHTTPResponse(request_id, 200, "ok");
        }
        else if (what == "where")
        {
            // where|secret|its address
            g_collars = llListReplaceList(g_collars, [llList2String(parts, 2)], index + 1, index + 1);
            llHTTPResponse(request_id, 200, find_free_spot());
        }
        else if (what == "bye")
        {
            // bye|secret
            g_collars = llDeleteSubList(g_collars, index, index + 2);
            llHTTPResponse(request_id, 200, "ok");
        }
        else
        {
            llHTTPResponse(request_id, 400, "?");
        }
    }

    http_response(key request_id, integer status, list metadata, string body)
    {
        integer request_index = llListFindList(g_requests, [request_id]);
        if (request_index == -1) return;
        string secret = llList2String(g_requests, request_index + 1);
        g_requests = llDeleteSubList(g_requests, request_index, request_index + 1);
        integer index = find_collar(secret);
        if (index == -1) return;
        key wearer = llList2Key(g_collars, index + 2);

        if (status == 403)
        {
            // It isn't on our leash any more
            g_collars = llDeleteSubList(g_collars, index, index + 2);
            return;
        }

        if (status == 404)
        {
            // The address stopped working, it sends a new one
            g_collars = llListReplaceList(g_collars, [""], index + 1, index + 1);
            return;
        }

        // Something went wrong on the way. Try again the next time
        if (status != 200) return;

        if (body == "held")
        {
            send_collar_message(get_name_link(wearer) + " can't follow you: something holds them in place.");
        }
        else if (body == "blocked")
        {
            send_collar_message(get_name_link(wearer) + " can't follow you: the land blocks teleports.");
        }
        else if (body == "no RLV")
        {
            send_collar_message(get_name_link(wearer) + " can't follow you: they have no RLV.");
        }
    }
}
