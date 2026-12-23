// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_relay.lsl
//
//  The RLV relay: lets furniture, traps and other devices restrict the
//  wearer. Its menu and the Allow or Deny question are in rlv_rmenu.lsl.
//
//    Off   ignores every device.
//    Ask   the wearer allows or denies each new device. Their own devices
//          are always allowed. Owners' and Trust's can be, in the menu.
//    Auto  allows every device.
//
//  Devices of someone who is blocked are always refused.
//
//  The relay follows the RLV Relay specification 1.100 and ORG 0004:
//    - A device sends "name,<wearer>,command|command|..." on RELAY_CHANNEL
//      and gets an answer for every command: "ok" or "ko" (refused).
//    - Restrictions and =force need permission. Taking restrictions off,
//      questions and "!" commands don't.
//    - After a login every device is asked if it's still there. Those that
//      answer get their restrictions back.
//
//  Saved in linkset data:
//    $relay_mode       0 = Off, 1 = Ask, 2 = Auto
//    $relay_trust_p, $relay_trust_s  "1" = allow owners' / Trust's devices
//    $relay_sources    the devices that hold restrictions
//    $relay_src:<id>   the restrictions of a device
//    $relay_sit:<id>   what a device keeps the wearer seated on
//    $relay_ask:<id>   messages that wait for the wearer's answer
//    rlv_req:relay     all of it together, for rlv_core.lsl
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAX_DEVICES     = 3;               // that can hold restrictions at once. The menu has 3 buttons
integer MAX_WAITING     = 5;               // devices that can wait for the wearer's answer
integer MAX_REMEMBERED  = 10;              // allowed or denied devices to remember
float   PING_TIMEOUT    = 30.0;            // seconds for devices to answer after a login
float   ASK_AGAIN_WAIT  = 120.0;           // seconds before a device can ask again when the wearer didn't answer
float   SESSION_TIMEOUT = 300.0;           // seconds a device without restrictions stays allowed
integer DEFAULT_MODE    = 1;               // after a reset: 0 = Off, 1 = Ask, 2 = Auto
string  RELAY_NAME      = "Collar Relay";  // what devices see, without "," or "!"

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ACCESS_CHANGED            = 2004;      // the access list changed
integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|"
integer RLV_TOGGLE                = 3003;      // RLV was turned on ("1") or off ("0")
integer RELAY_RELEASE             = 3102;      // from the menu: "all, a device or nothing|what the menu wants back"
integer RELAY_RELEASED            = 3103;      // the answer: "how many|what the menu wanted back"
integer RELAY_ASK                 = 3104;      // rlv_rmenu.lsl asks the wearer about device id. NULL_KEY = nothing to ask
integer RELAY_ANSWER              = 3105;      // "1" = allow, "0" = deny, "-1" = no answer. id = the device, NULL_KEY = ask again
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_CHAT                  = 9995;      // settings.lsl says this to id
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RELAY PROTOCOL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RELAY_CHANNEL = -1812221819;
string  ANYONE        = "ffffffff-ffff-ffff-ffff-ffffffffffff";  // used by devices that don't look for one person

// Kinds of commands
integer KIND_NONE   = -1;  // not a relay command, gets no answer
integer KIND_META   = 0;   // starts with "!"
integer KIND_REMOVE = 1;   // takes restrictions off
integer KIND_QUERY  = 2;   // a question, answered on a channel
integer KIND_ASK    = 3;   // needs permission

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ROLE_BLOCKED = 0;
integer ROLE_TRUST   = 1;
integer ROLE_OWNER   = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_relay_listener;  // 0 = not listening
list    g_waiting;         // devices that wait for the wearer's answer, the oldest first
list    g_allowed;         // [device, time of its last message, ...]
list    g_denied;
list    g_unanswered;      // [device, when it can ask again, ...]
list    g_pinged;          // devices that still have to answer after a login
string  g_last_sit;        // "device|seat", a sit without "unsit" so far

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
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

list add_device(list devices, string device)
{
    if (llListFindList(devices, [device]) == -1) devices += [device];
    if (llGetListLength(devices) > MAX_REMEMBERED) devices = llDeleteSubList(devices, 0, 0);

    return devices;
}

list remove_device(list devices, string device)
{
    integer index = llListFindList(devices, [device]);
    if (index != -1) devices = llDeleteSubList(devices, index, index);

    return devices;
}

// Listens only while the relay and RLV are on.
update_listener(integer rlv_on)
{
    integer should_listen = ((integer)llLinksetDataRead("$relay_mode") != 0 && rlv_on);
    if (should_listen && !g_relay_listener)
    {
        g_relay_listener = llListen(RELAY_CHANNEL, "", NULL_KEY, "");
    }
    else if (!should_listen && g_relay_listener)
    {
        llListenRemove(g_relay_listener);
        g_relay_listener = 0;
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer get_role(key person)
{
    list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
    integer index = llListFindList(users, [(string)person]);
    if (index == -1) return -1;

    return (integer)llList2String(users, index + 1);
}

// TRUE for a device of someone who is blocked. Never for the wearer's own.
integer is_blocked(key device)
{
    key owner = llGetOwnerKey(device);
    return ((owner != llGetOwner()) && (get_role(owner) == ROLE_BLOCKED));
}

// 1 = allow, 0 = ask the wearer, -1 = refuse.
integer check_device(key device)
{
    key owner = llGetOwnerKey(device);
    integer role = get_role(owner);
    if (is_blocked(device)) return -1;
    if ((integer)llLinksetDataRead("$relay_mode") == 2) return 1;
    if (owner == llGetOwner()) return 1;
    if (role == ROLE_OWNER && llLinksetDataRead("$relay_trust_p") == "1") return 1;
    if (role == ROLE_TRUST && llLinksetDataRead("$relay_trust_s") == "1") return 1;

    return 0;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DEVICES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

list get_devices()
{
    return llParseString2List(llLinksetDataRead("$relay_sources"), [","], []);
}

save_devices(list devices)
{
    llLinksetDataWrite("$relay_sources", llDumpList2String(devices, ","));
}

// A device without restrictions is forgotten after a while, and has to ask again.
integer is_allowed(string device)
{
    integer index = llListFindList(g_allowed, [device]);
    if (index == -1) return FALSE;
    if (llGetTime() - llList2Float(g_allowed, index + 1) > SESSION_TIMEOUT &&
        llListFindList(get_devices(), [device]) == -1)
    {
        g_allowed = llDeleteSubList(g_allowed, index, index + 1);
        return FALSE;
    }

    g_allowed = llListReplaceList(g_allowed, [llGetTime()], index + 1, index + 1);

    return TRUE;
}

allow_device(string device)
{
    forget_device(device);
    g_allowed += [device, llGetTime()];
    if (llGetListLength(g_allowed) > MAX_REMEMBERED * 2)
    {
        g_allowed = llDeleteSubList(g_allowed, 0, 1);
    }
}

forget_device(string device)
{
    integer index = llListFindList(g_allowed, [device]);
    if (index != -1) g_allowed = llDeleteSubList(g_allowed, index, index + 1);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RESTRICTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Puts the restrictions of every device together for rlv_core.lsl.
update_restrictions()
{
    list devices = get_devices();
    string all = ",";
    integer device_count = llGetListLength(devices);
    integer i;

    for (i = 0; i < device_count; ++i)
    {
        // A device that didn't answer yet after a login doesn't count
        string device = llList2String(devices, i);
        if (llListFindList(g_pinged, [device]) == -1)
        {
            list restrictions = llParseString2List(llLinksetDataRead("$relay_src:" + device), [","], []);
            integer count = llGetListLength(restrictions);
            integer j;

            for (j = 0; j < count; ++j)
            {
                string restriction = llList2String(restrictions, j);
                if (llSubStringIndex(all, "," + restriction + ",") == -1) all += restriction + ",";
            }
        }
    }

    string value = "";
    if (all != ",") value = llGetSubString(all, 1, -2);

    if (value != llLinksetDataRead("rlv_req:relay"))
    {
        llLinksetDataWrite("rlv_req:relay", value);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

// Call update_restrictions afterwards.
clear_device(string device)
{
    if (llSubStringIndex(g_last_sit, device + "|") == 0) g_last_sit = "";
    llLinksetDataDelete("$relay_src:" + device);
    llLinksetDataDelete("$relay_sit:" + device);
    list devices = get_devices();
    integer index = llListFindList(devices, [device]);
    if (index != -1) save_devices(llDeleteSubList(devices, index, index));
}

// FALSE when there are too many devices.
integer add_restriction(string device, string restriction)
{
    list devices = get_devices();
    if (llListFindList(devices, [device]) == -1)
    {
        if (llGetListLength(devices) >= MAX_DEVICES) return FALSE;
        save_devices(devices + [device]);
    }

    string data_key = "$relay_src:" + device;
    list restrictions = llParseString2List(llLinksetDataRead(data_key), [","], []);
    if (llListFindList(restrictions, [restriction]) == -1)
    {
        llLinksetDataWrite(data_key, llDumpList2String(restrictions + [restriction], ","));
    }

    return TRUE;
}

// Takes off the restriction, or everything that contains the text when is_exact is FALSE.
remove_restrictions(string device, string text, integer is_exact)
{
    string data_key = "$relay_src:" + device;
    list restrictions = llParseString2List(llLinksetDataRead(data_key), [","], []);
    integer i = llGetListLength(restrictions) - 1;

    while (i >= 0)
    {
        string restriction = llList2String(restrictions, i);
        if (restriction == text || (!is_exact && llSubStringIndex(restriction, text) != -1))
        {
            restrictions = llDeleteSubList(restrictions, i, i);
        }

        --i;
    }

    if (restrictions == []) clear_device(device);
    else llLinksetDataWrite(data_key, llDumpList2String(restrictions, ","));
    if (llListFindList(restrictions, ["unsit"]) == -1) llLinksetDataDelete("$relay_sit:" + device);
}

// Remembers what the device keeps the wearer seated on, to sit them back there after a login.
save_seat(string device)
{
    string seat = "";
    if (llLinksetDataRead("$relay_sit:" + device) != "") return;

    if (llSubStringIndex(g_last_sit, device + "|") == 0)
    {
        seat = llDeleteSubString(g_last_sit, 0, llStringLength(device));
        g_last_sit = "";
    }
    else if (llGetAgentInfo(llGetOwner()) & AGENT_ON_OBJECT)
    {
        seat = (string)llList2Key(llGetObjectDetails(llGetOwner(), [OBJECT_ROOT]), 0);
    }

    if (seat != "") llLinksetDataWrite("$relay_sit:" + device, seat);
}

sit_back(string device)
{
    string seat = llLinksetDataRead("$relay_sit:" + device);
    list restrictions = llParseString2List(llLinksetDataRead("$relay_src:" + device), [","], []);
    if (seat != "" && llListFindList(restrictions, ["unsit"]) != -1)
    {
        llOwnerSay("@sit:" + seat + "=force");
    }
}

// Gives the number of devices that held restrictions.
integer release_all()
{
    list devices = get_devices();
    integer count = llGetListLength(devices);
    integer i;

    for (i = 0; i < count; ++i)
    {
        string device = llList2String(devices, i);
        llRegionSayTo((key)device, RELAY_CHANNEL, "release," + device + ",!release,ok");
        llLinksetDataDelete("$relay_src:" + device);
        llLinksetDataDelete("$relay_sit:" + device);
    }

    save_devices([]);
    g_allowed = [];

    // A fresh start: denied devices can ask again
    g_denied = [];
    g_unanswered = [];
    g_pinged = [];
    llSetTimerEvent(0.0);

    if (g_waiting != [])
    {
        while (g_waiting != [])
        {
            finish_oldest(FALSE);
        }

        ask_next();
    }

    update_restrictions();

    return count;
}

release_device(string device)
{
    llRegionSayTo((key)device, RELAY_CHANNEL, "release," + device + ",!release,ok");
    clear_device(device);
    forget_device(device);
    g_pinged = remove_device(g_pinged, device);
    update_restrictions();
}

// Someone got blocked: let go of their devices.
release_blocked()
{
    list devices = get_devices();
    integer i = llGetListLength(devices);
    while (i--)
    {
        string device = llList2String(devices, i);
        if (is_blocked((key)device)) release_device(device);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RELAY PROTOCOL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

send_reply(key device, string request_name, string command, string result)
{
    llRegionSayTo(device, RELAY_CHANNEL, request_name + "," + (string)device + "," + command + "," + result);
}

refuse_all(key device, string request_name, list commands)
{
    integer count = llGetListLength(commands);
    integer i;
    for (i = 0; i < count; ++i)
    {
        string command = llList2String(commands, i);
        if (get_command_kind(command) != KIND_NONE && command != "!pong")
        {
            send_reply(device, request_name, command, "ko");
        }
    }
}

integer get_command_kind(string command)
{
    string first = llGetSubString(command, 0, 0);
    if (first == "!") return KIND_META;
    if (first != "@") return KIND_NONE;
    string value = "";
    integer equals = llSubStringIndex(command, "=");
    if (equals != -1) value = llDeleteSubString(command, 0, equals);

    if (llSubStringIndex(command, "@clear") == 0 || value == "y" || value == "rem")
    {
        return KIND_REMOVE;
    }

    // A number is the channel for an answer
    if (value != "" && (string)((integer)value) == value) return KIND_QUERY;

    return KIND_ASK;
}

integer needs_permission(list commands)
{
    integer count = llGetListLength(commands);
    integer i;
    for (i = 0; i < count; ++i)
    {
        if (get_command_kind(llList2String(commands, i)) == KIND_ASK) return TRUE;
    }

    return FALSE;
}

// Runs the commands in order and answers each one. When it isn't allowed, only those that need
// permission are refused.
run_commands(key device, string request_name, list commands, integer is_allowed)
{
    string device_id = (string)device;
    integer has_no_rlv = (llLinksetDataRead("$rlv_detected") == "0");
    integer has_changed = FALSE;
    integer count = llGetListLength(commands);
    integer i;

    for (i = 0; i < count; ++i)
    {
        string command = llList2String(commands, i);
        integer command_kind = get_command_kind(command);
        string result = "ok";

        if (command_kind == KIND_NONE)
        {
            result = "";
        }
        else if (command_kind == KIND_META)
        {
            // The rest after a "/" doesn't count
            string meta_name = llList2String(llParseString2List(command, ["/"], []), 0);
            if (meta_name == "!release")
            {
                clear_device(device_id);
                forget_device(device_id);
                has_changed = TRUE;
            }
            else if (meta_name == "!version")
            {
                result = "1100";
            }
            else if (meta_name == "!implversion")
            {
                result = "ORG=0004/" + RELAY_NAME;
            }
            else if (meta_name == "!x-orgversions")
            {
                result = "ORG=0004";
            }
            else if (meta_name == "!pong")
            {
                result = "";
            }
            else
            {
                result = "ko";
            }
        }
        else if ((command_kind == KIND_ASK && !is_allowed) || (command_kind != KIND_REMOVE && has_no_rlv))
        {
            result = "ko";
        }
        else
        {
            string body = llGetSubString(command, 1, -1);
            string behaviour = body;
            string value = "";
            integer equals = llSubStringIndex(body, "=");

            if (equals != -1)
            {
                behaviour = llGetSubString(body, 0, equals - 1);
                value = llDeleteSubString(body, 0, equals);
            }

            if (behaviour == "clear")
            {
                if (value == "") clear_device(device_id);
                else remove_restrictions(device_id, value, FALSE);
                has_changed = TRUE;
            }
            else if (value == "n" || value == "add")
            {
                if (add_restriction(device_id, behaviour))
                {
                    if (behaviour == "unsit") save_seat(device_id);
                    has_changed = TRUE;
                }
                else
                {
                    result = "ko";
                }
            }
            else if (value == "y" || value == "rem")
            {
                remove_restrictions(device_id, behaviour, TRUE);
                has_changed = TRUE;
            }
            else
            {
                // A force or a question. Send the restrictions first, so everything happens in the
                // device's order
                if (value == "force" && llSubStringIndex(behaviour, "sit:") == 0)
                {
                    string seat = llDeleteSubString(behaviour, 0, 3);
                    if (llListFindList(
                        llParseString2List(llLinksetDataRead("$relay_src:" + device_id), [","], []), ["unsit"]
                    ) == -1)
                    {
                        g_last_sit = device_id + "|" + seat;
                    }
                    else if (seat != "")
                    {
                        llLinksetDataWrite("$relay_sit:" + device_id, seat);
                    }
                }

                if (has_changed) update_restrictions();
                has_changed = FALSE;

                if (llLinksetDataRead("$rlv_detected") == "1")
                {
                    llMessageLinked(LINK_THIS, RLV_FORCE, body + "|", NULL_KEY);
                }
                else
                {
                    llOwnerSay(command);
                }
            }
        }

        if (result != "") send_reply(device, request_name, command, result);
    }

    if (has_changed) update_restrictions();
}

handle_relay_message(key device, string msg)
{
    list parts = llParseStringKeepNulls(msg, [","], []);
    if (llGetListLength(parts) != 3) return;
    string target = llList2String(parts, 1);
    string body = llList2String(parts, 2);

    // Only for this wearer or for anyone. Some devices answer a ping with the relay's own key
    if (target != (string)llGetOwner() &&
        target != ANYONE &&
        !(target == (string)llGetKey() && body == "!pong"))
    {
        return;
    }

    // Only objects use the relay
    if (llGetOwnerKey(device) == device) return;

    string device_id = (string)device;
    string request_name = llList2String(parts, 0);
    list commands = llParseString2List(body, ["|"], []);

    if (is_blocked(device))
    {
        if (llListFindList(get_devices(), [device_id]) != -1) release_device(device_id);
        refuse_all(device, request_name, commands);
        return;
    }

    // It answered after a login, so it gets its restrictions back
    if (llListFindList(g_pinged, [device_id]) != -1)
    {
        g_pinged = remove_device(g_pinged, device_id);
        allow_device(device_id);
        update_restrictions();
        sit_back(device_id);
    }

    // The wearer still has to answer about this device. Keep its messages in order
    if (llListFindList(g_waiting, [device_id]) != -1)
    {
        add_to_queue(device_id, msg);
        return;
    }

    // Without RLV there is nothing to ask
    if (llLinksetDataRead("$rlv_detected") == "0")
    {
        run_commands(device, request_name, commands, FALSE);
        return;
    }

    integer has_permission = is_allowed(device_id);
    if (llListFindList(get_devices(), [device_id]) != -1) has_permission = TRUE;

    if (!has_permission && needs_permission(commands))
    {
        integer verdict = -1;

        // The wearer didn't answer last time: refuse until it can ask again
        integer late_index = llListFindList(g_unanswered, [device_id]);
        if (late_index != -1 && llGetTime() >= llList2Float(g_unanswered, late_index + 1))
        {
            g_unanswered = llDeleteSubList(g_unanswered, late_index, late_index + 1);
            late_index = -1;
        }

        if (late_index == -1 && llListFindList(g_denied, [device_id]) == -1)
        {
            verdict = check_device(device);
        }

        if (verdict == 0)
        {
            add_to_queue(device_id, msg);
            return;
        }

        if (verdict == 1)
        {
            allow_device(device_id);
            has_permission = TRUE;
        }
        else if (late_index == -1)
        {
            g_denied = add_device(g_denied, device_id);
        }
    }

    run_commands(device, request_name, commands, has_permission);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ASKING THE WEARER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Keeps the messages of a device until the wearer answers.
add_to_queue(string device, string msg)
{
    if (llListFindList(g_waiting, [device]) == -1 && llGetListLength(g_waiting) >= MAX_WAITING)
    {
        list message_parts = llParseStringKeepNulls(msg, [","], []);
        refuse_all(
            (key)device,
            llList2String(message_parts, 0),
            llParseString2List(llList2String(message_parts, 2), ["|"], [])
        );
        return;
    }

    string data_key = "$relay_ask:" + device;
    string stored = llLinksetDataRead(data_key);
    if (llStringLength(stored) + llStringLength(msg) < 4000)
    {
        if (stored != "") stored += "\n";
        llLinksetDataWrite(data_key, stored + msg);
    }
    else
    {
        // Too much is waiting already
        list parts = llParseStringKeepNulls(msg, [","], []);
        refuse_all(
            (key)device, llList2String(parts, 0), llParseString2List(llList2String(parts, 2), ["|"], [])
        );
    }

    if (llListFindList(g_waiting, [device]) == -1)
    {
        g_waiting += [device];
        if (llGetListLength(g_waiting) == 1) ask_next();
    }
}

// rlv_rmenu.lsl asks about the oldest device, or closes the question.
ask_next()
{
    key device = NULL_KEY;
    if (g_waiting != []) device = (key)llList2String(g_waiting, 0);
    llMessageLinked(LINK_THIS, RELAY_ASK, "", device);
}

// 1 = allow, 0 = deny, -1 = the wearer didn't answer.
finish_oldest(integer answer)
{
    string device = llList2String(g_waiting, 0);
    g_waiting = llDeleteSubList(g_waiting, 0, 0);
    string data_key = "$relay_ask:" + device;
    list messages = llParseString2List(llLinksetDataRead(data_key), ["\n"], []);
    llLinksetDataDelete(data_key);

    // Its owner was blocked in the meantime
    if (is_blocked((key)device)) answer = FALSE;

    if (answer == 1)
    {
        allow_device(device);
    }
    else if (answer == -1)
    {
        g_unanswered += [device, llGetTime() + ASK_AGAIN_WAIT];
        if (llGetListLength(g_unanswered) > MAX_REMEMBERED * 2)
        {
            g_unanswered = llDeleteSubList(g_unanswered, 0, 1);
        }

        answer = FALSE;
    }
    else
    {
        g_denied = add_device(g_denied, device);
    }

    // Everything it sent, in the same order
    integer count = llGetListLength(messages);
    integer i;
    for (i = 0; i < count; ++i)
    {
        list parts = llParseStringKeepNulls(llList2String(messages, i), [","], []);
        list commands = llParseString2List(llList2String(parts, 2), ["|"], []);
        run_commands((key)device, llList2String(parts, 0), commands, answer);
    }
}

handle_answer(integer answer)
{
    finish_oldest(answer);
    ask_next();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// AFTER A LOGIN
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// RLV forgot everything, so ask every device if it's still there.
ping_devices()
{
    integer i;
    integer count = llGetListLength(g_waiting);
    if (count)
    {
        for (i = 0; i < count; ++i)
        {
            llLinksetDataDelete("$relay_ask:" + llList2String(g_waiting, i));
        }

        g_waiting = [];
        ask_next();
    }

    g_allowed = [];
    g_denied = [];
    g_unanswered = [];

    g_pinged = get_devices();
    count = llGetListLength(g_pinged);
    if (count == 0) return;

    for (i = 0; i < count; ++i)
    {
        string device = llList2String(g_pinged, i);
        llRegionSayTo((key)device, RELAY_CHANNEL, "ping," + device + ",ping,ping");
    }

    update_restrictions();
    llSetTimerEvent(PING_TIMEOUT);
}

clear_unanswered()
{
    integer count = llGetListLength(g_pinged);
    integer i;
    for (i = 0; i < count; ++i)
    {
        clear_device(llList2String(g_pinged, i));
    }

    g_pinged = [];
    update_restrictions();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        // An update keeps the mode, any other reset starts with the default
        if ((llLinksetDataRead("$ho_restart") == "") || (llLinksetDataRead("$relay_mode") == ""))
        {
            llLinksetDataWrite("$relay_mode", (string)DEFAULT_MODE);
        }

        // Questions don't survive a reset
        llLinksetDataDeleteFound("^\\$relay_ask:", "");
        ask_next();
        update_listener(llLinksetDataRead("$rlv_enabled") != "0");
        update_restrictions();
    }

    attach(key id)
    {
        if (id) ping_devices();
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            report_memory(str);
        }
        else if (num == ACCESS_CHANGED)
        {
            release_blocked();
        }
        else if (num == RELAY_RELEASE)
        {
            // The menu looked if they may do this. The mode can be new, too
            list parts = llParseStringKeepNulls(str, ["|"], []);
            string what = llList2String(parts, 0);
            integer released_count = 0;

            if (what == "all")
            {
                released_count = release_all();
            }
            else if (what != "")
            {
                if (llListFindList(get_devices(), [what]) != -1) released_count = 1;
                release_device(what);
            }

            update_listener(llLinksetDataRead("$rlv_enabled") != "0");
            llMessageLinked(
                LINK_THIS, RELAY_RELEASED, (string)released_count + "|" + llList2String(parts, 1), id
            );
        }
        else if (num == RELAY_ANSWER)
        {
            // Only an answer about the device that was asked about counts
            if (id == NULL_KEY) ask_next();
            else if (llList2String(g_waiting, 0) == (string)id) handle_answer((integer)str);
        }
        else if (num == RLV_TOGGLE)
        {
            if (str == "0") release_all();
            update_listener(str == "1");
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        // The old HUD is still worn and in charge
        if ((channel == RELAY_CHANNEL) && (llLinksetDataRead("$ho_beside") == ""))
        {
            handle_relay_message(id, msg);
        }
    }

    timer()
    {
        // These devices didn't answer after the login
        llSetTimerEvent(0.0);
        clear_unanswered();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDeleteFound("^\\$relay_", "");
            llLinksetDataDelete("rlv_req:relay");
            llResetScript();
        }
    }
}
