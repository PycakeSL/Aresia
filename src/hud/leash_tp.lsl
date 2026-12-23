// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  leash_tp.lsl
//
//  Teleports the wearer when walking on the leash can't get them to the
//  holder. Needs RLV.
//
//    Follow   the holder went to another region. This only works while they
//             wear the leash holder object (holder.lsl): the two objects
//             send each other a web address, so they can talk between
//             regions. Leash → Configure → Auto TP turns it off.
//    Unstick  the wearer is stuck behind a wall, or was left far behind in
//             the same region.
//
//  The wearer isn't teleported while something holds them in place: Park,
//  Stay Seated, a relay device, a cage, or a teleport restriction of a
//  higher rank than the leash's.
//
//  Land with a landing point sends every teleport there. The leash then
//  walks the wearer the rest of the way.
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer UNSTICK           = TRUE;                        // FALSE turns Unstick off
float   CHECK_INTERVAL    = 1.0;                         // seconds between checks while leashed
float   WALL_MARGIN       = 4.0;                         // metres past the leash length before looking for a wall
float   FAR_MARGIN        = 30.0;                        // metres past the leash length that count as left behind
float   STUCK_TIME        = 3.0;                         // seconds of being stuck before a teleport
float   TELEPORT_COOLDOWN = 10.0;                        // seconds between two teleports
float   CAGE_RADIUS       = 2.5;                         // metres around the wearer to look for a cage
integer CAGE_WALLS        = 7;                           // walls in this many of 8 directions are a cage
float   ASK_DELAY         = 10.0;                        // seconds the holder is gone before asking where they are
float   ASK_INTERVAL      = 30.0;                        // seconds between those questions
integer HOLDER_CHANNEL    = -48120127;                   // the leash holder object, the same as in holder.lsl
string  TELEPORT_LIFTS    = "tploc,tplm,tplocal,unsit";  // the collar's own restrictions taken off for the teleport

// The plugins' data, to find the rank of their restrictions: [plugin, data key, place of the rank]. The
// same as in rlv_core.lsl
list PLUGIN_RANKS = [
    "timer", "$timer_now", 5, "curfew", "$curfew", 7, "locations", "$locations", 4,
    "antiafk", "$antiafk", 9, "proximity", "$proximity", 5
];

// A relay device with one of these holds the wearer in place
list RELAY_HOLDS = ["unsit", "tploc", "tplm", "tplocal", "sittp"];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_FORCE                   = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer MEMORY_REPORT               = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_CHAT                    = 9995;      // settings.lsl says this to id
integer LEASH_CONFIG_REQUEST_UPDATE = 251422;    // leash.lsl sends LEASH_STATE again
integer LEASH_STATE                 = 23274275;  // "target|mode|length", or "" when not leashed

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer LEASH_MODE_AVATAR = 0;  // held by a person

// How land handles teleports (PARCEL_DETAILS_TP_ROUTING)
integer ROUTING_BLOCKED  = 0;
integer ROUTING_ANYWHERE = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The leash
key     g_leash_target = NULL_KEY;  // NULL_KEY = not leashed
integer g_leash_mode;
float   g_leash_length;

// The link with the holder object
string  g_leash_secret;    // made for this leash, the holder object has it too
string  g_own_url;         // "" = none yet
key     g_url_request;
float   g_url_retry_time;  // when to ask for an address again
string  g_holder_url;      // "" = not known
key     g_where_request;   // our "where are you?"
key     g_hello_request;   // our "this is my address"
integer g_hello_listener;

// Being stuck
float   g_stuck_since;  // 0.0 = not stuck
float   g_last_distance;
float   g_last_teleport_time = -100.0;
integer g_was_told;     // the wearer knows why there was no teleport

// The holder went away
float g_gone_since;     // 0.0 = they're here
float g_last_ask_time = -100.0;
float g_arrive_before;  // a teleport to the holder is on its way until then
float g_arrive_check_time;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// TRUE when RLV is on in the menu and the viewer has it.
integer is_rlv_active()
{
    if (llLinksetDataRead("$rlv_enabled") == "0") return FALSE;
    return (llLinksetDataRead("$rlv_detected") == "1");
}

vector get_wearer_position()
{
    return llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
}

integer is_sitting()
{
    return ((llGetAgentInfo(llGetOwner()) & (AGENT_SITTING | AGENT_ON_OBJECT)) != 0);
}

string get_holder_link()
{
    return "secondlife:///app/agent/" + (string)g_leash_target + "/about";
}

key send_http(string url, string body)
{
    return llHTTPRequest(url, [HTTP_METHOD, "POST", HTTP_MIMETYPE, "text/plain;charset=utf-8"], body);
}

report_memory(string keep_free)
{
    if (keep_free != "")
    {
        integer memory_limit = llGetUsedMemory() + (integer)keep_free;
        if (memory_limit > 65536) memory_limit = 65536;
        llSetMemoryLimit(memory_limit);
    }
    else
    {
        send_message(
            llGetOwner(),
            llGetScriptName() + " → used " + (string)llGetUsedMemory() + ", free " +
                (string)llGetFreeMemory() + ", limit " + (string)llGetMemoryLimit()
        );
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// 2 = owner, 1 = trust, 0 = the wearer, -1 = anyone else.
integer get_rank(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return 2;
    if (llSubStringIndex(users, "," + (string)id + ",1,") != -1) return 1;
    if (id == llGetOwner()) return 0;

    return -1;
}

// TRUE when set_rank is above user_rank and someone of that rank (or higher) is still listed.
integer outranks(integer set_rank, integer user_rank)
{
    if (user_rank >= set_rank) return FALSE;
    if (set_rank <= 0) return TRUE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";

    return (llSubStringIndex(users, ",2,") != -1 || (set_rank == 1 && llSubStringIndex(users, ",1,") != -1));
}

// The rank of who put the leash on, or the holder's when that is higher. "" = not known.
string get_teleport_rank()
{
    string leash_rank = llLinksetDataRead("$leash_rank");
    if (leash_rank == "") return "";
    integer holder_rank = get_rank(g_leash_target);
    if (holder_rank > (integer)leash_rank) return (string)holder_rank;

    return leash_rank;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// HELD IN PLACE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Why the wearer has to stay where they are, or "".
string get_hold_reason()
{
    if (llLinksetDataRead("$anim_park") != "") return "you're parked";
    if (llLinksetDataRead("rlv_req:sit") != "") return "Stay Seated holds you";
    list restrictions = llParseString2List(llLinksetDataRead("rlv_req:relay"), [","], []);
    integer count = llGetListLength(restrictions);
    integer i;

    for (i = 0; i < count; ++i)
    {
        string behaviour = llList2String(llParseString2List(llList2String(restrictions, i), [":"], []), 0);
        if (llListFindList(RELAY_HOLDS, [behaviour]) != -1) return "a relay device holds you";
    }

    if (is_held_by_menu()) return "a higher rank's Restrictions limit teleports";

    // A plugin's restriction, set by a higher rank
    string rank = get_teleport_rank();
    if (rank != "")
    {
        for (i = 0; i < llGetListLength(PLUGIN_RANKS); i += 3)
        {
            string plugin = llList2String(PLUGIN_RANKS, i);
            string limits = "," + llLinksetDataRead("rlv_req:" + plugin) + ",";
            if (llSubStringIndex(limits, ",tploc,") != -1 ||
                llSubStringIndex(limits, ",tplocal") != -1 ||
                (llSubStringIndex(limits, ",unsit,") != -1 && is_sitting()))
            {
                list plugin_data = llParseStringKeepNulls(
                    llLinksetDataRead(llList2String(PLUGIN_RANKS, i + 1)), ["|"], []
                );
                if (outranks(
                    (integer)llList2String(plugin_data, llList2Integer(PLUGIN_RANKS, i + 2)), (integer)rank
                ))
                {
                    return "a higher rank's " + llLinksetDataRead("plugin_" + plugin) + " limits teleports";
                }
            }
        }
    }

    return "";
}

// A restriction from the menu that stops teleports, set by a higher rank.
integer is_held_by_menu()
{
    string rank = get_teleport_rank();
    if (rank == "" || llLinksetDataRead("$lock_status") != "1") return FALSE;
    list restrictions = llParseString2List(llLinksetDataRead("rlv_req:menu"), [","], []);
    list ranks = llParseString2List(llLinksetDataRead("$rlv_menu_ranks"), [","], []);
    integer count = llGetListLength(restrictions);
    integer i;

    for (i = 0; i < count; ++i)
    {
        string behaviour = llList2String(llParseString2List(llList2String(restrictions, i), [":"], []), 0);
        if (behaviour == "tploc" || behaviour == "tplocal" || (behaviour == "unsit" && is_sitting()))
        {
            if (outranks((integer)llList2String(ranks, i), (integer)rank)) return TRUE;
        }
    }

    return FALSE;
}

// TRUE with walls close by in nearly every direction.
integer is_in_cage(vector position)
{
    integer walls = 0;
    integer i;
    for (i = 0; i < 8; ++i)
    {
        float angle = (float)i * PI / 4.0;
        list ray = llCastRay(
            position,
            position + <llCos(angle),
            llSin(angle),
            0.0> * CAGE_RADIUS,
            [RC_REJECT_TYPES, RC_REJECT_AGENTS | RC_REJECT_LAND, RC_MAX_HITS, 1]
        );
        if (llList2Integer(ray, -1) != 0) ++walls;
    }

    return (walls >= CAGE_WALLS);
}

integer is_wall_between(vector wearer_position, vector target_position)
{
    list ray = llCastRay(
        wearer_position,
        target_position,
        [RC_REJECT_TYPES, RC_REJECT_AGENTS, RC_MAX_HITS, 1, RC_DATA_FLAGS, RC_GET_ROOT_KEY]
    );
    if (llList2Integer(ray, -1) <= 0) return FALSE;

    // The object they're tied to isn't a wall
    return (llList2Key(ray, 0) != llList2Key(llGetObjectDetails(g_leash_target, [OBJECT_ROOT]), 0));
}

// People don't count.
integer is_path_clear(vector from, vector to)
{
    return (llList2Integer(
        llCastRay(from, to, [RC_REJECT_TYPES, RC_REJECT_AGENTS, RC_MAX_HITS, 1]), -1
    ) == 0);
}

reset_checks()
{
    g_stuck_since = 0.0;
    g_last_distance = 0.0;
    g_was_told = FALSE;
    g_gone_since = 0.0;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// TELEPORTING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// target is a place on the world map: the region's corner + the position in it.
teleport(vector target)
{
    g_last_teleport_time = llGetTime();
    g_stuck_since = 0.0;
    llMessageLinked(
        LINK_THIS,
        RLV_FORCE,
        "tpto:" + (string)target.x + "/" + (string)target.y + "/" + (string)target.z + "=force|" +
            TELEPORT_LIFTS + "|" + get_teleport_rank(),
        NULL_KEY
    );
}

// A free spot with a floor, about a metre from the holder, or the holder's own.
vector find_free_spot(vector holder_position, rotation holder_rotation)
{
    list offsets = [
        <-1.0, 0.0, 0.0>,
        <0.0, 1.0, 0.0>,
        <0.0, -1.0, 0.0>,
        <1.0, 0.0, 0.0>
    ];
    integer i;
    for (i = 0; i < 4; ++i)
    {
        vector spot = holder_position + llList2Vector(offsets, i) * holder_rotation;
        if (is_path_clear(holder_position, spot) && !is_path_clear(spot, spot - <0.0, 0.0, 3.0>))
        {
            return spot;
        }
    }

    return holder_position;
}

// FALSE when the land has a landing point, or blocks teleports.
integer teleport_to_holder(vector holder_position, rotation holder_rotation)
{
    vector spot = find_free_spot(holder_position, holder_rotation);
    if (llList2Integer(llGetParcelDetails(spot, [PARCEL_DETAILS_TP_ROUTING]), 0) != ROUTING_ANYWHERE)
    {
        return FALSE;
    }

    teleport(spot + llGetRegionCorner());

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// FOLLOW TO ANOTHER REGION
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// TRUE when a person holds the leash and Auto TP is on.
integer is_following()
{
    return (llLinksetDataRead("$leash_autotp") != "0" &&
        g_leash_target != NULL_KEY &&
        g_leash_mode == LEASH_MODE_AVATAR);
}

request_url()
{
    if (g_own_url != "") llReleaseURL(g_own_url);
    g_own_url = "";
    g_url_retry_time = 0.0;
    g_url_request = llRequestURL();
}

// By chat when the holder is here, and to their address when it's known.
send_own_url()
{
    if (g_own_url == "" || g_leash_secret == "") return;
    string msg = "collar|" + g_leash_secret + "|" + g_own_url;
    llRegionSayTo(g_leash_target, HOLDER_CHANNEL, msg);
    if (g_holder_url != "") g_hello_request = send_http(g_holder_url, msg);
}

end_holder_link()
{
    if (g_leash_secret != "")
    {
        // Only one of the two: the holder refuses a second "bye"
        if (llGetObjectDetails(g_leash_target, [OBJECT_POS]) != [])
        {
            llRegionSayTo(g_leash_target, HOLDER_CHANNEL, "bye|" + g_leash_secret);
        }
        else if (g_holder_url != "")
        {
            send_http(g_holder_url, "bye|" + g_leash_secret);
        }
    }

    if (g_own_url != "") llReleaseURL(g_own_url);
    llListenRemove(g_hello_listener);
    g_hello_listener = 0;
    g_own_url = "";
    g_url_request = NULL_KEY;
    g_url_retry_time = 0.0;
    g_holder_url = "";
    g_leash_secret = "";
}

// The result is the answer for the holder object.
string follow_holder(vector target, integer routing)
{
    if (!is_rlv_active()) return "no RLV";

    // The holder came back in the meantime
    list details = llGetObjectDetails(g_leash_target, [OBJECT_POS]);
    if (details != [] &&
        llVecDist(get_wearer_position(), llList2Vector(details, 0)) <= g_leash_length + WALL_MARGIN)
    {
        return "here";
    }

    if (llGetTime() - g_last_teleport_time < TELEPORT_COOLDOWN) return "busy";
    string reason = get_hold_reason();
    if (reason == "" && is_in_cage(get_wearer_position()))
    {
        reason = "something has you closed in (a cage?)";
    }

    if (reason != "")
    {
        send_message(llGetOwner(), "You can't follow " + get_holder_link() + ": " + reason + ".");
        return "held";
    }

    if (routing == ROUTING_BLOCKED)
    {
        send_message(llGetOwner(), "You can't follow " + get_holder_link() + ": the land blocks teleports.");
        return "blocked";
    }

    teleport(target);
    g_arrive_before = llGetTime() + 60.0;

    return "ok";
}

// A landing point can have put the wearer somewhere else. Try once more from here.
check_arrival()
{
    g_arrive_before = 0.0;
    list details = llGetObjectDetails(g_leash_target, [OBJECT_POS, OBJECT_ROT]);
    if (details == []) return;
    vector holder_position = llList2Vector(details, 0);
    if (llVecDist(get_wearer_position(), holder_position) <= g_leash_length + WALL_MARGIN) return;
    if (get_hold_reason() != "") return;

    if (!teleport_to_holder(holder_position, llList2Rot(details, 1)))
    {
        send_message(
            llGetOwner(),
            "You landed away from " + get_holder_link() + " (landing point). The leash walks you over."
        );
    }
}

ask_where_holder_is()
{
    float now = llGetTime();
    if (g_gone_since == 0.0) g_gone_since = now;
    if (!is_following() || g_holder_url == "" || g_own_url == "") return;
    if (now - g_gone_since < ASK_DELAY || now - g_last_ask_time < ASK_INTERVAL) return;
    g_last_ask_time = now;
    g_where_request = send_http(g_holder_url, "where|" + g_leash_secret + "|" + g_own_url);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UNSTICK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

check_distance()
{
    list details = llGetObjectDetails(g_leash_target, [OBJECT_POS, OBJECT_ROT]);
    if (details == [])
    {
        ask_where_holder_is();
        return;
    }

    g_gone_since = 0.0;
    if (!UNSTICK || !is_rlv_active()) return;

    vector holder_position = llList2Vector(details, 0);
    vector wearer_position = get_wearer_position();
    float distance = llVecDist(wearer_position, holder_position);
    float now = llGetTime();

    if (distance <= g_leash_length + WALL_MARGIN || is_sitting())
    {
        reset_checks();
        return;
    }

    // Far away counts right away. Closer by, only with a wall in between and when they aren't walking
    // around it
    integer is_getting_closer = (g_last_distance > 0.0 && distance < g_last_distance - 0.5);
    g_last_distance = distance;

    if (distance <= g_leash_length + FAR_MARGIN)
    {
        if (is_getting_closer || !is_wall_between(wearer_position, holder_position))
        {
            g_stuck_since = 0.0;
            return;
        }
    }

    if (g_stuck_since == 0.0) g_stuck_since = now;
    if (now - g_stuck_since < STUCK_TIME || now - g_last_teleport_time < TELEPORT_COOLDOWN) return;

    string reason = get_hold_reason();
    if (reason == "" && is_in_cage(wearer_position))
    {
        reason = "something has you closed in (a cage?)";
    }

    if (reason == "" && teleport_to_holder(holder_position, llList2Rot(details, 1))) return;

    string msg = "The leash can't teleport you: " + reason + ".";
    if (reason == "") msg = "The leash can't teleport you here: the land has a landing point.";
    if (!g_was_told) send_message(llGetOwner(), msg);
    g_was_told = TRUE;
    g_stuck_since = 0.0;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH STATE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

update_leash_state(string info)
{
    list parts = llParseString2List(info, ["|"], []);
    key target = NULL_KEY;
    if (info != "") target = (key)llList2String(parts, 0);
    integer mode = (integer)llList2String(parts, 1);
    g_leash_length = (float)llList2String(parts, 2);

    // The same leash, with its link as it should be
    if (target == g_leash_target && mode == g_leash_mode && ((g_leash_secret != "") == is_following()))
    {
        return;
    }

    if (g_leash_target != NULL_KEY) end_holder_link();
    g_leash_target = target;
    g_leash_mode = mode;
    g_arrive_before = 0.0;
    g_arrive_check_time = 0.0;
    reset_checks();

    if (target == NULL_KEY)
    {
        llSetTimerEvent(0.0);
        return;
    }

    if (is_following())
    {
        g_leash_secret = (string)llGenerateKey();
        g_hello_listener = llListen(HOLDER_CHANNEL, "", NULL_KEY, "hello");
        request_url();
    }

    llSetTimerEvent(CHECK_INTERVAL);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
    }

    attach(key id)
    {
        // The old web address stopped working
        if (id != NULL_KEY && is_following()) request_url();
        reset_checks();
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == LEASH_STATE) update_leash_state(str);
        else if (num == MEMORY_REPORT) report_memory(str);
    }

    listen(integer channel, string name, key id, string msg)
    {
        // The holder object says hello: send it our address
        if (channel == HOLDER_CHANNEL && is_following() && llGetOwnerKey(id) == g_leash_target)
        {
            send_own_url();
        }
    }

    http_request(key request_id, string method, string body)
    {
        if (method == URL_REQUEST_GRANTED)
        {
            if (request_id != g_url_request || !is_following())
            {
                llReleaseURL(body);
                return;
            }

            g_own_url = body;
            send_own_url();
            return;
        }

        if (method == URL_REQUEST_DENIED)
        {
            if (request_id == g_url_request) g_url_retry_time = llGetTime() + 60.0;
            return;
        }

        // A message from the holder object. It has to know the secret and belong to the holder
        list parts = llParseStringKeepNulls(body, ["|"], []);
        string what = llList2String(parts, 0);
        if (method != "POST" ||
            !is_following() ||
            llList2String(parts, 1) != g_leash_secret ||
            llGetHTTPHeader(request_id, "x-secondlife-owner-key") != (string)g_leash_target)
        {
            llHTTPResponse(request_id, 403, "no");
            return;
        }

        // hi|secret|its address
        if (what == "hi")
        {
            g_holder_url = llList2String(parts, 2);
            llHTTPResponse(request_id, 200, "ok");
        }
        else if (what == "tp")
        {
            // tp|secret|place|routing|its address
            g_holder_url = llList2String(parts, 4);
            llHTTPResponse(
                request_id,
                200,
                follow_holder((vector)llList2String(parts, 2), (integer)llList2String(parts, 3))
            );
        }
        else
        {
            llHTTPResponse(request_id, 400, "?");
        }
    }

    http_response(key request_id, integer status, list metadata, string body)
    {
        // Every script gets every answer: only look at our own
        if (request_id != g_where_request && request_id != g_hello_request) return;

        if (status == 403 || status == 404)
        {
            // The holder object moved or is gone. It sends a new address itself
            g_holder_url = "";
            return;
        }

        // The answer to "where are you?"
        if (request_id == g_where_request && status == 200 && is_following())
        {
            list parts = llParseStringKeepNulls(body, ["|"], []);
            follow_holder((vector)llList2String(parts, 0), (integer)llList2String(parts, 1));
        }
    }

    timer()
    {
        if (g_leash_target == NULL_KEY)
        {
            llSetTimerEvent(0.0);
            return;
        }

        float now = llGetTime();
        if (g_url_retry_time > 0.0 && now >= g_url_retry_time && is_following()) request_url();

        if (g_arrive_check_time > 0.0 && now >= g_arrive_check_time)
        {
            g_arrive_check_time = 0.0;
            check_arrival();
        }

        check_distance();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER) llResetScript();

        if (change & (CHANGED_REGION | CHANGED_REGION_START))
        {
            // A web address only works in the region where it was made
            if (is_following()) request_url();
        }

        if (change & (CHANGED_REGION | CHANGED_TELEPORT))
        {
            reset_checks();

            // See where the teleport ended
            if (llGetTime() < g_arrive_before) g_arrive_check_time = llGetTime() + 4.0;
        }
    }
}
