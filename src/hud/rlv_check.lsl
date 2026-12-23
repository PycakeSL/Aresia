// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_check.lsl
//
//  Checks whether the viewer has RLV, one request at a time.
//
//  A script sends UTIL_VERSION_CHECK with a token as the key. This script
//  sends @version to the viewer and answers with the same token:
//    UTIL_VERSION_RESPONSE_200   RLV answered (str = the viewer's version)
//    UTIL_VERSION_RESPONSE_408   no answer in time
//
//  The viewer may still be loading at login, so it keeps asking, a bit
//  slower each time. The request's str is how many seconds to keep trying:
//  "" = DEFAULT_TIMEOUT, a negative number = ask once and say nothing.
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

float FIRST_DELAY     = 1.0;   // seconds before asking a second time
float MAX_DELAY       = 8.0;   // the wait doubles each time, up to this
float DEFAULT_TIMEOUT = 30.0;  // seconds without an answer before RLV counts as not found

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer UTIL_VERSION_CHECK        = 9901;
integer UTIL_VERSION_RESPONSE_200 = 9902;
integer UTIL_VERSION_RESPONSE_408 = 9903;
integer MEMORY_REPORT             = 9990;  // bytes to keep free, or "" to say the memory use
integer SAY_CHAT                  = 9995;  // settings.lsl says this to id

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_viewer_channel;
integer g_viewer_listener;

// The check that's running
integer g_is_checking = FALSE;
string  g_active_token;
integer g_is_quiet_check;  // asks once and says nothing
float   g_timeout;
float   g_give_up_time;
float   g_next_delay;

// The checks still waiting: [token, timeout, ...]
list g_check_queue;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// With a number: sets the memory limit to what's used plus a third of it (this script is small).
// Without: says the numbers.
report_memory(string spare_bytes)
{
    if (spare_bytes != "")
    {
        integer memory_limit = llGetUsedMemory() + (integer)spare_bytes / 3;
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
// RLV CHECK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

start_next_check()
{
    integer queue_length = llGetListLength(g_check_queue);

    if (queue_length == 0)
    {
        g_is_checking = FALSE;
        g_active_token = "";
        return;
    }

    g_active_token = llList2String(g_check_queue, 0);
    g_timeout = (float)llList2String(g_check_queue, 1);
    g_is_quiet_check = (g_timeout < 0.0);
    if (g_is_quiet_check) g_timeout = -g_timeout;
    else if (g_timeout == 0.0) g_timeout = DEFAULT_TIMEOUT;
    g_check_queue = llDeleteSubList(g_check_queue, 0, 1);

    g_is_checking = TRUE;
    g_next_delay = FIRST_DELAY;

    // The timer runs once, after the timeout
    if (g_is_quiet_check) g_next_delay = g_timeout + 0.5;
    g_give_up_time = llGetTime() + g_timeout;

    if (g_viewer_listener)
    {
        llListenRemove(g_viewer_listener);
        g_viewer_listener = 0;
    }

    g_viewer_channel = llFloor(llFrand(899999) + 100000);
    g_viewer_listener = llListen(g_viewer_channel, "", llGetOwner(), "");

    llSetTimerEvent(g_next_delay);

    llOwnerSay("@version=" + (string)g_viewer_channel);
}

// RLV isn't there, so every check still in line gets the same answer.
fail_waiting_checks()
{
    integer queue_length = llGetListLength(g_check_queue);
    integer i;

    for (i = 0; i < queue_length; i += 2)
    {
        string waiting_token = llList2String(g_check_queue, i);
        llMessageLinked(LINK_THIS, UTIL_VERSION_RESPONSE_408, "", (key)waiting_token);
    }

    g_check_queue = [];
    g_is_checking = FALSE;
    g_active_token = "";

    if (g_viewer_listener)
    {
        llListenRemove(g_viewer_listener);
        g_viewer_listener = 0;
    }

    llSetTimerEvent(0.0);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_check_queue = [];
        g_is_checking = FALSE;
        g_active_token = "";
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            report_memory(str);
            return;
        }

        if (num == UTIL_VERSION_CHECK)
        {
            string new_token = (string)id;

            // Skip a check that's already in line or running
            if (llListFindList(g_check_queue, [new_token]) == -1 && g_active_token != new_token)
            {
                g_check_queue += [new_token, str];
            }

            if (!g_is_checking) start_next_check();
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_viewer_channel)
        {
            llSetTimerEvent(0.0);

            if (g_viewer_listener)
            {
                llListenRemove(g_viewer_listener);
                g_viewer_listener = 0;
            }

            llMessageLinked(LINK_THIS, UTIL_VERSION_RESPONSE_200, msg, (key)g_active_token);

            start_next_check();
        }
    }

    timer()
    {
        if (llGetTime() >= g_give_up_time)
        {
            // No answer at all (not said while an update has stopped the scripts)
            if ((!g_is_quiet_check) && (llLinksetDataRead("$ho_stopped") == ""))
            {
                send_message(
                    llGetOwner(),
                    "RLV wasn't found: your viewer didn't answer for " + (string)((integer)g_timeout) +
                        " seconds. Turn RLV on in your viewer and relog, then use RLV → Disable and Enable to check again."
                );
            }

            llMessageLinked(LINK_THIS, UTIL_VERSION_RESPONSE_408, "", (key)g_active_token);

            fail_waiting_checks();
            return;
        }

        // Ask again: the viewer may still be loading
        llOwnerSay("@version=" + (string)g_viewer_channel);
        g_next_delay *= 2.0;
        if (g_next_delay > MAX_DELAY) g_next_delay = MAX_DELAY;
        float time_left = g_give_up_time - llGetTime();
        if (time_left < g_next_delay) g_next_delay = time_left;
        if (g_next_delay < 0.1) g_next_delay = 0.1;
        llSetTimerEvent(g_next_delay);
    }
}
