// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_core.lsl
//
//  The RLV engine. Every script saves the restrictions it wants in linkset
//  data under "rlv_req:<source>". This script puts them all together and
//  sends the viewer only what changed. It also turns RLV on and off, runs
//  the RLV check (through rlv_check.lsl) and sends one-time force commands.
//
//  RLV is used while $rlv_enabled isn't "0" and the viewer answered the
//  check ($rlv_detected = "1"). A plugin's restrictions are dropped when
//  its script is taken out of the HUD.
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAX_COMMAND_LENGTH = 900;             // longest line sent to the viewer (chat stops at 1024 bytes)
integer ENABLE_TIMEOUT     = 5;               // seconds Enable waits for the viewer's answer
list    RECHECK_DELAYS     = [60, 120, 240];  // after a login without an answer: seconds before each new try
integer RECHECK_TIMEOUT    = 10;              // seconds the viewer has to answer one of those

// The plugins whose restrictions have a rank: [source, linkset data key, which part of it is the rank]
// leash_tp.lsl has the same list
list PLUGIN_RANKS = [
    "timer", "$timer_now", 5, "curfew", "$curfew", 7, "locations", "$locations", 4,
    "antiafk", "$antiafk", 9, "proximity", "$proximity", 5
];

// The collar's own sources. Any other source is a plugin, named like its script without the "*"
list OWN_SOURCES = ["menu", "leash", "dialogs", "relay", "sit", "except", "anim"];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_MENU                  = 3000;      // opens the RLV menu
integer RLV_FORCE                 = 3002;      // "command|lifted restrictions|rank|p" (see force_command)
integer RLV_TOGGLE                = 3003;      // "1" = turn RLV on, "0" = off
integer RLV_CHECKED               = 3004;      // tells every script the check is done: "1" = found, "0" = not found
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // the saved restrictions changed ("full" = send all of them again)
integer UTIL_VERSION_CHECK        = 9901;      // asks rlv_check.lsl
integer UTIL_VERSION_RESPONSE_200 = 9902;      // RLV answered, str = the viewer's version
integer UTIL_VERSION_RESPONSE_408 = 9903;      // no answer
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_ERROR                 = 9993;      // settings.lsl says these to id
integer SAY_CHAT                  = 9995;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  g_pending_commands;    // RLV commands waiting to be sent
string  g_check_token;         // the RLV check we're waiting for
key     g_menu_user;           // pressed Enable, gets the menu when the check is done
integer g_recheck_count = -1;  // tries since the login, -1 = no more needed

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// TRUE when RLV is on in the menu and the viewer has it.
integer is_rlv_active()
{
    if (llLinksetDataRead("$rlv_enabled") == "0") return FALSE;
    return (llLinksetDataRead("$rlv_detected") == "1");
}

// TRUE when set_rank is above user_rank and someone of that rank (or higher) is still listed.
integer outranks(integer set_rank, integer user_rank)
{
    if (user_rank >= set_rank) return FALSE;
    if (set_rank <= 0) return TRUE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";

    return (llSubStringIndex(users, ",2,") != -1 || (set_rank == 1 && llSubStringIndex(users, ",1,") != -1));
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// With a number: sets the memory limit to what's used plus that. Without: says the numbers.
report_memory(string spare_bytes)
{
    if (spare_bytes != "")
    {
        integer memory_limit = llGetUsedMemory() + (integer)spare_bytes;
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
// SENDING COMMANDS TO THE VIEWER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

add_command(string command)
{
    if (g_pending_commands != "" &&
        llStringLength(g_pending_commands) + llStringLength(command) + 1 > MAX_COMMAND_LENGTH)
    {
        send_commands();
    }

    if (g_pending_commands != "") g_pending_commands += ",";
    g_pending_commands += command;
}

send_commands()
{
    if (g_pending_commands != "") llOwnerSay("@" + g_pending_commands);
    g_pending_commands = "";
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RESTRICTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Drops the restrictions of plugins whose script isn't in the HUD.
// TRUE when any were dropped.
integer remove_missing_plugins()
{
    integer anything_removed = FALSE;
    list sources = llLinksetDataFindKeys("^rlv_req:", 0, 0);
    integer source_index = llGetListLength(sources);

    while (source_index--)
    {
        string source = llDeleteSubString(llList2String(sources, source_index), 0, 7);
        if (llListFindList(OWN_SOURCES, [source]) == -1)
        {
            // A second copy is named "*curfew 1"
            integer is_installed = FALSE;
            integer script_index = llGetInventoryNumber(INVENTORY_SCRIPT);
            while (script_index--)
            {
                if (llSubStringIndex(
                    llToLower(llGetInventoryName(INVENTORY_SCRIPT, script_index)), "*" + llToLower(source)
                ) == 0)
                {
                    is_installed = TRUE;
                }
            }

            if (!is_installed)
            {
                llLinksetDataDelete("rlv_req:" + source);
                anything_removed = TRUE;
            }
        }
    }

    return anything_removed;
}

// Puts all sources together and sends what changed.
// send_all sends everything, for when the viewer forgot it (relog, RLV turned on).
apply_restrictions(integer send_all)
{
    if (!is_rlv_active()) return;

    // The lists get long; main.lsl brings the limit down again
    llSetMemoryLimit(65536);
    integer locked = (llLinksetDataRead("$lock_status") == "1");

    // 1. Collect everything wanted now, as ",a,b,c,"
    string wanted = ",";
    list sources = llLinksetDataFindKeys("^rlv_req:", 0, 0);
    integer source_index;
    integer source_count = llGetListLength(sources);

    for (source_index = 0; source_index < source_count; ++source_index)
    {
        string source = llList2String(sources, source_index);

        // The Restrictions menu only counts while the collar is locked
        if (source != "rlv_req:menu" || locked)
        {
            list requests = llParseString2List(llLinksetDataRead(source), [","], []);
            integer request_index;
            integer request_count = llGetListLength(requests);

            for (request_index = 0; request_index < request_count; ++request_index)
            {
                string request = llStringTrim(llList2String(requests, request_index), STRING_TRIM);

                // "x=add" is the same as "x": save it once
                if (llGetSubString(request, -4, -1) == "=add")
                {
                    request = llDeleteSubString(request, -4, -1);
                }

                if (request != "" && llSubStringIndex(wanted, "," + request + ",") == -1)
                {
                    wanted += request + ",";
                }
            }
        }
    }

    string previous = "," + llLinksetDataRead("$sys_active_rlv") + ",";
    list restrictions = llParseString2List(previous, [","], []);
    integer count = llGetListLength(restrictions);
    integer i;

    // 2. Lift what is no longer wanted
    for (i = 0; i < count; ++i)
    {
        string old_item = llList2String(restrictions, i);
        if (llSubStringIndex(wanted, "," + old_item + ",") == -1)
        {
            if (llSubStringIndex(old_item, "=add") != -1)
            {
                add_command(llDeleteSubString(old_item, -4, -1) + "=rem");
            }
            else if (llSubStringIndex(old_item, "=") == -1)
            {
                add_command(old_item + "=y");
            }
        }
    }

    // 3. Send what is new
    restrictions = llParseString2List(wanted, [","], []);
    count = llGetListLength(restrictions);
    for (i = 0; i < count; ++i)
    {
        string new_item = llList2String(restrictions, i);
        if (send_all || llSubStringIndex(previous, "," + new_item + ",") == -1)
        {
            if (llSubStringIndex(new_item, "=") != -1) add_command(new_item);
            else add_command(new_item + "=n");
        }
    }

    restrictions = [];
    send_commands();

    string active_restrictions = "";
    if (wanted != ",") active_restrictions = llGetSubString(wanted, 1, -2);
    llLinksetDataWrite("$sys_active_rlv", active_restrictions);
}

// Runs a one-time command like "sit:<uuid>=force". Restrictions in the lifted list are
// taken off for a moment and put back after it. With a rank, the ones set by someone of
// a higher rank stay on; "p" ignores the menu and relay restrictions.
force_command(string data)
{
    if (!is_rlv_active()) return;

    list parts = llParseStringKeepNulls(data, ["|"], []);
    list lifted_types = llParseString2List(llList2String(parts, 1), [","], []);
    list active_restrictions = llParseString2List(llLinksetDataRead("$sys_active_rlv"), [","], []);

    integer has_rank = (llList2String(parts, 2) != "");
    integer rank = (integer)llList2String(parts, 2);
    string protected = "";
    list menu_restrictions = [];
    list menu_ranks = [];
    integer i;

    if (lifted_types == []) active_restrictions = [];
    else llSetMemoryLimit(65536);

    if (has_rank && lifted_types != [])
    {
        protected = ",";

        if (llList2String(parts, 3) != "p")
        {
            protected = "," + llLinksetDataRead("rlv_req:relay") + ",";

            // Menu restrictions only count while the collar is locked
            if (llLinksetDataRead("$lock_status") == "1")
            {
                menu_restrictions = llParseString2List(llLinksetDataRead("rlv_req:menu"), [","], []);
                menu_ranks = llParseString2List(llLinksetDataRead("$rlv_menu_ranks"), [","], []);
            }
        }

        // A plugin's restrictions set by a higher rank stay on
        for (i = 0; i < llGetListLength(PLUGIN_RANKS); i += 3)
        {
            string plugin_restrictions = llLinksetDataRead("rlv_req:" + llList2String(PLUGIN_RANKS, i));
            if (plugin_restrictions != "")
            {
                list plugin_data = llParseStringKeepNulls(
                    llLinksetDataRead(llList2String(PLUGIN_RANKS, i + 1)), ["|"], []
                );
                if (outranks((integer)llList2String(plugin_data, llList2Integer(PLUGIN_RANKS, i + 2)), rank))
                {
                    protected += plugin_restrictions + ",";
                }
            }
        }
    }

    string lift_commands = "";
    string restore_commands = "";
    integer count = llGetListLength(active_restrictions);

    for (i = 0; i < count; ++i)
    {
        string restriction = llList2String(active_restrictions, i);
        if (llSubStringIndex(restriction, "=") == -1)
        {
            string restriction_type = llList2String(llParseString2List(restriction, [":"], []), 0);
            if (llListFindList(lifted_types, [restriction_type]) != -1)
            {
                integer keep = FALSE;
                if (has_rank)
                {
                    integer menu_index = llListFindList(menu_restrictions, [restriction]);
                    if (llSubStringIndex(protected, "," + restriction + ",") != -1)
                    {
                        keep = TRUE;
                    }
                    else if (menu_index != -1)
                    {
                        if (outranks((integer)llList2String(menu_ranks, menu_index), rank))
                        {
                            keep = TRUE;
                        }
                    }
                }

                if (!keep)
                {
                    lift_commands += restriction + "=y,";
                    restore_commands += "," + restriction + "=n";
                }
            }
        }
    }

    llOwnerSay("@" + lift_commands + llList2String(parts, 0) + restore_commands);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RLV ON / OFF
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// timeout "" = a login's check, which tries again later when nothing answers.
start_rlv_check(string timeout)
{
    if (llLinksetDataRead("$rlv_enabled") == "0") return;
    if (!llGetAttached()) return;
    llSetTimerEvent(0.0);
    g_recheck_count = 0;
    if (timeout != "") g_recheck_count = -1;
    llLinksetDataWrite("$rlv_detected", "");
    g_check_token = (string)llFloor(llFrand(899999.0) + 100000.0);
    llMessageLinked(LINK_THIS, UTIL_VERSION_CHECK, timeout, g_check_token);
}

toggle_rlv(integer turn_on, key id)
{
    if (turn_on)
    {
        llLinksetDataWrite("$rlv_enabled", "1");

        // Worn: the menu opens when the viewer has answered
        if (llGetAttached())
        {
            g_menu_user = id;
            start_rlv_check((string)ENABLE_TIMEOUT);
            return;
        }
    }
    else
    {
        if (llLinksetDataRead("$rlv_detected") == "1") llOwnerSay("@clear");
        llLinksetDataWrite("$rlv_enabled", "0");
        llLinksetDataWrite("$rlv_detected", "0");
        llLinksetDataWrite("$sys_active_rlv", "");
    }

    if (id) llMessageLinked(LINK_THIS, RLV_MENU, "", id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        if (llLinksetDataRead("$rlv_enabled") == "") llLinksetDataWrite("$rlv_enabled", "1");
        remove_missing_plugins();
        start_rlv_check("");
    }

    attach(key id)
    {
        // The viewer forgot every restriction (login, or just worn)
        if (id)
        {
            g_menu_user = "";
            start_rlv_check("");
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            report_memory(str);
            return;
        }

        if (num == REFRESH_BASE_RESTRICTIONS)
        {
            apply_restrictions(str == "full");
        }
        else if (num == RLV_FORCE)
        {
            force_command(str);
        }
        else if (num == RLV_TOGGLE)
        {
            toggle_rlv(str == "1", id);
        }
        else if ((num == UTIL_VERSION_RESPONSE_200) || (num == UTIL_VERSION_RESPONSE_408))
        {
            if ((string)id != g_check_token) return;
            string found = (string)(num == UTIL_VERSION_RESPONSE_200);

            // A later try: "not found" was already said
            integer is_recheck = (g_recheck_count > 0);

            if (found == "1")
            {
                g_recheck_count = -1;
            }
            else if (g_recheck_count >= 0 && g_recheck_count < llGetListLength(RECHECK_DELAYS))
            {
                llSetTimerEvent((float)llList2Integer(RECHECK_DELAYS, g_recheck_count));
                ++g_recheck_count;
            }

            if (is_recheck)
            {
                if (found == "0") return;
                send_message(llGetOwner(), "RLV found. The collar's RLV works now.");
            }

            llLinksetDataWrite("$rlv_detected", found);

            if (found == "1")
            {
                llLinksetDataWrite("$rlv_version", str);
                apply_restrictions(TRUE);
            }
            else
            {
                llLinksetDataWrite("$sys_active_rlv", "");
            }

            llMessageLinked(LINK_THIS, RLV_CHECKED, found, NULL_KEY);

            // After Enable: open the menu with the answer
            if (g_menu_user)
            {
                if ((found == "0") && (g_menu_user != llGetOwner()))
                {
                    llMessageLinked(
                        LINK_THIS, SAY_ERROR, "RLV isn't on in the wearer's viewer.", g_menu_user
                    );
                }

                llMessageLinked(LINK_THIS, RLV_MENU, "", g_menu_user);
            }

            g_menu_user = "";
        }
    }

    timer()
    {
        // Try again after a login without an answer
        llSetTimerEvent(0.0);

        if (llLinksetDataRead("$rlv_enabled") == "0" || llLinksetDataRead("$rlv_detected") != "0")
        {
            return;
        }

        g_check_token = (string)llFloor(llFrand(899999.0) + 100000.0);
        llMessageLinked(LINK_THIS, UTIL_VERSION_CHECK, (string)(-RECHECK_TIMEOUT), g_check_token);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDelete("$sys_active_rlv");
            llLinksetDataDelete("$rlv_enabled");
            llLinksetDataDelete("$rlv_detected");
            llLinksetDataDelete("$rlv_version");
            llResetScript();
        }

        if (change & CHANGED_INVENTORY)
        {
            if (remove_missing_plugins()) apply_restrictions(FALSE);
        }
    }
}
