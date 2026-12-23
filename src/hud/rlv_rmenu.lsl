// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_rmenu.lsl
//
//  The Relay menu (RLV → Relay), and the Allow or Deny question for a new
//  device. The relay itself is rlv_relay.lsl: it does the releasing, and
//  answers when it's done.
//
//    Mode      Off, Ask or Auto.
//    Wearer    the locked wearer can change the settings.
//    Owners    owners' devices are allowed without asking.
//    Trust     Trust's devices are allowed without asking.
//    Helpless  the locked wearer can't release devices.
//    Clear     releases every device. The numbers release one.
//
//  Owners and the wearer change the settings. Releasing a device needs the
//  rank of its owner, or being the wearer.
//
//  Chat: relay off|ask|auto | relay helpless|wearer on|off | relay clear
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAX_NAME_LENGTH = 12;    // longer names are cut, or the dialog gets too long
float   ASK_TIMEOUT     = 60.0;  // seconds to answer the question

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_MENU       = 3000;  // opens the RLV menu
integer RELAY_MENU     = 3100;  // opens this menu
integer RELAY_CLEAR    = 3101;  // Clear All in the RLV menu
integer RELAY_RELEASE  = 3102;  // "all, a device or nothing|what to do afterwards"
integer RELAY_RELEASED = 3103;  // the answer: "how many|what to do afterwards"
integer RELAY_ASK      = 3104;  // asks the wearer about device id. NULL_KEY = nothing to ask
integer RELAY_ANSWER   = 3105;  // "1" = allow, "0" = deny, "-1" = no answer. id = the device, NULL_KEY = ask again
integer CHAT_COMMAND   = 7000;  // a chat command, id = who said it
integer MEMORY_REPORT  = 9990;  // bytes to keep free, or "" to say the memory use
integer SAY_DENIED     = 9991;  // settings.lsl says these to id
integer SAY_ERROR      = 9993;
integer SAY_CHAT       = 9995;

// What to do afterwards:
// menu   open this menu
// clear  say how many were released, then open this menu
// hub    say how many were released, then open the RLV menu
// say    only say how many were released (chat command)
// none   nothing (chat command)

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  DIVIDER    = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
integer RANK_OWNER = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu
integer g_menu_channel;
integer g_menu_listener;
key     g_menu_user;
integer g_no_menu;  // a chat command: don't open the menu after it

// The question
integer g_ask_channel;
integer g_ask_listener;
key     g_ask_device;  // NULL_KEY = nothing to ask

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// Tells someone they can't do that (settings.lsl says it).
send_denied(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_DENIED, msg, id);
}

integer count_bytes(string text)
{
    string encoded = llStringToBase64(text);
    integer padding = (llGetSubString(encoded, -1, -1) == "=") + (llGetSubString(encoded, -2, -2) == "=");

    return llStringLength(encoded) / 4 * 3 - padding;
}

// Cuts the text to what fits in a dialog.
string fit_dialog_text(string text)
{
    while (count_bytes(text) > 508)
    {
        text = llDeleteSubString(text, -2, -1);
    }

    return text;
}

string get_mark(integer is_on)
{
    if (is_on) return "✔";
    return "✕";
}

string get_device_name(key device)
{
    string name = llKey2Name(device);
    if (name == "") return "(not here)";

    return llGetSubString(name, 0, MAX_NAME_LENGTH - 1);
}

list get_devices()
{
    return llParseString2List(llLinksetDataRead("$relay_sources"), [","], []);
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

integer has_access(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    string id_entry = "," + (string)id + ",";
    if (llSubStringIndex(users, id_entry + "2,") != -1 || llSubStringIndex(users, id_entry + "1,") != -1)
    {
        return TRUE;
    }

    if (llSubStringIndex(users, id_entry + "0,") != -1)
    {
        return (id == llGetOwner() &&
            llSubStringIndex(users, ",2,") == -1 &&
            llLinksetDataRead("$captured") == "");
    }

    if (id == llGetOwner()) return TRUE;

    return (llLinksetDataRead("$auth_public") == "1" ||
        (llLinksetDataRead("$auth_friends") == "1" && llIsFriend(id)) ||
        (llLinksetDataRead("$auth_group") == "1" && llSameGroup(id)));
}

integer is_locked()
{
    return (llLinksetDataRead("$lock_status") == "1");
}

integer is_locked_wearer(key id)
{
    if (id != llGetOwner() || !is_locked()) return FALSE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return FALSE;

    return (llSubStringIndex(users, ",2,") != -1 ||
        (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
        llLinksetDataRead("$captured") != "");
}

integer can_change_settings(key id)
{
    if (id != llGetOwner()) return (get_rank(id) == RANK_OWNER);
    if (!is_locked_wearer(id)) return TRUE;

    return (llLinksetDataRead("$relay_wearer") != "0");
}

// The Wearer button. Not for the locked wearer.
integer can_change_wearer(key id)
{
    if (id != llGetOwner()) return (get_rank(id) == RANK_OWNER);
    return !is_locked_wearer(id);
}

// device is "" for all of them. Says why not.
integer can_release(key id, string device)
{
    if (id == llGetOwner())
    {
        if (!is_locked_wearer(id) || llLinksetDataRead("$relay_helpless") != "1") return TRUE;
        send_helpless(id);
        return FALSE;
    }

    // Everyone else needs at least the rank of the device's owner
    list devices = [device];
    if (device == "") devices = get_devices();
    integer rank = get_rank(id);
    integer i = llGetListLength(devices);
    while (i--)
    {
        if (rank < get_rank(llGetOwnerKey((key)llList2String(devices, i))))
        {
            send_denied(id, "Someone with a higher rank set this.");
            return FALSE;
        }
    }

    return TRUE;
}

// TRUE when it's refused, and says why.
integer refuse_settings(key id)
{
    if (can_change_settings(id)) return FALSE;
    if (id == llGetOwner()) send_denied(id, "The relay's Wearer setting is off.");
    else send_denied(id, "Only an owner can do that.");

    return TRUE;
}

integer refuse_wearer(key id)
{
    if (can_change_wearer(id)) return FALSE;
    if (id == llGetOwner()) send_denied(id, "The collar is locked tight.");
    else send_denied(id, "Only an owner can do that.");

    return TRUE;
}

send_helpless(key id)
{
    send_denied(id, "Helpless is on.");
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    if (g_no_menu) return;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;

    list modes = ["Off", "Ask", "Auto"];
    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Relay\n\n" +
        "▸ Settings\n" +
        "  ↳ Mode → " + llList2String(modes, (integer)llLinksetDataRead("$relay_mode")) + "\n" +
        "  ↳ Wearer → " + get_mark(llLinksetDataRead("$relay_wearer") != "0") + "\n" +
        "  ↳ Owners → " + get_mark(llLinksetDataRead("$relay_trust_p") == "1") + "\n" +
        "  ↳ Trust → " + get_mark(llLinksetDataRead("$relay_trust_s") == "1") + "\n" +
        "  ↳ Helpless → " + get_mark(llLinksetDataRead("$relay_helpless") == "1") + "\n\n" +
        "▸ Sources\n";

    list devices = get_devices();
    integer count = llGetListLength(devices);
    integer i;

    for (i = 0; i < count; ++i)
    {
        description += "  ↳ " + (string)(i + 1) + " → " + get_device_name((key)llList2String(devices, i)) +
            "\n";
    }

    if (count == 0) description += "  ↳ None\n";
    description += "\n" + DIVIDER + "\n" + "Choose a source number to release it.";

    list buttons = ["Back", "Clear", "--", "Mode", "Wearer", "--", "Owners", "Trust", "Helpless"];
    for (i = 0; i < 3; ++i)
    {
        if (i < count) buttons += [(string)(i + 1)];
        else buttons += ["--"];
    }

    llDialog(id, fit_dialog_text(description), buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS CHANGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

request_release(string what, string afterwards, key id)
{
    llMessageLinked(LINK_THIS, RELAY_RELEASE, what + "|" + afterwards, id);
}

toggle_setting(key id, string setting)
{
    if (refuse_settings(id)) return;
    if (llLinksetDataRead(setting) == "1") llLinksetDataWrite(setting, "0");
    else llLinksetDataWrite(setting, "1");
}

// mode -1 is the next one. TRUE when rlv_relay.lsl got it.
integer set_mode(key id, integer mode, string afterwards)
{
    if (refuse_settings(id)) return FALSE;
    if (mode < 0) mode = ((integer)llLinksetDataRead("$relay_mode") + 1) % 3;
    string what = "";
    if (mode == 0)
    {
        // Off releases every device, so that has to be allowed
        if (get_devices() != [])
        {
            if (!can_release(id, "")) return FALSE;
        }

        what = "all";
    }

    llLinksetDataWrite("$relay_mode", (string)mode);

    // rlv_relay.lsl listens or stops listening
    request_release(what, afterwards, id);

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_menu(key id, string msg)
{
    if (msg == "Back")
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
        llMessageLinked(LINK_THIS, RLV_MENU, "", id);
        return;
    }

    if (msg == "Clear")
    {
        if (can_release(id, ""))
        {
            request_release("all", llList2String(["clear", "say"], g_no_menu), id);
            return;
        }
    }
    else if (msg == "Mode")
    {
        if (set_mode(id, -1, "menu")) return;
    }
    else if (msg == "Wearer")
    {
        // "0" = off, anything else = on
        if (!refuse_wearer(id))
        {
            if (llLinksetDataRead("$relay_wearer") == "0") llLinksetDataWrite("$relay_wearer", "1");
            else llLinksetDataWrite("$relay_wearer", "0");
        }
    }
    else if (msg == "Owners")
    {
        toggle_setting(id, "$relay_trust_p");
    }
    else if (msg == "Trust")
    {
        toggle_setting(id, "$relay_trust_s");
    }
    else if (msg == "Helpless")
    {
        // The locked wearer can't turn it off while a device holds them
        if (!refuse_settings(id))
        {
            if (llLinksetDataRead("$relay_helpless") != "1")
            {
                llLinksetDataWrite("$relay_helpless", "1");
            }
            else if (is_locked_wearer(id) && get_devices() != [])
            {
                send_denied(id, "A relay device is active.");
            }
            else
            {
                llLinksetDataWrite("$relay_helpless", "0");
            }
        }
    }
    else
    {
        integer number = (integer)msg;
        list devices = get_devices();
        if (number >= 1 && number <= llGetListLength(devices))
        {
            if (can_release(id, llList2String(devices, number - 1)))
            {
                request_release(llList2String(devices, number - 1), "menu", id);
                return;
            }
        }
    }

    open_dialog(id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THE QUESTION
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// NULL_KEY closes the question.
ask_wearer(key device)
{
    llListenRemove(g_ask_listener);
    g_ask_listener = 0;
    g_ask_device = device;
    llSetTimerEvent(0.0);
    if (device == NULL_KEY) return;
    key wearer = llGetOwner();
    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Relay Request\n\n" +
        "▸ Object → " + get_device_name(device) + "\n" +
        "▸ Owner → secondlife:///app/agent/" + (string)llGetOwnerKey(device) + "/about\n\n" +
        DIVIDER + "\n" +
        "Allow this object to use your relay?";
    g_ask_listener = llListen(g_ask_channel, "", wearer, "");
    llDialog(wearer, fit_dialog_text(description), ["Deny", "--", "Allow"], g_ask_channel);
    llSetTimerEvent(ASK_TIMEOUT);
}

// 1 = allow, 0 = deny, -1 = no answer in time.
send_answer(integer reply)
{
    key device = g_ask_device;
    ask_wearer(NULL_KEY);
    llMessageLinked(LINK_THIS, RELAY_ANSWER, (string)reply, device);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        g_ask_channel = -1 - (integer)llFrand(2000000000.0);
        g_ask_device = NULL_KEY;

        // rlv_relay.lsl asks again when a device is still waiting
        llMessageLinked(LINK_THIS, RELAY_ANSWER, "", NULL_KEY);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            report_memory(str);
        }
        else if (num == RELAY_MENU)
        {
            open_dialog(id);
        }
        else if (num == RELAY_ASK)
        {
            ask_wearer(id);
        }
        else if (num == RELAY_CLEAR)
        {
            if (can_release(id, "")) request_release("all", "hub", id);
            else llMessageLinked(LINK_THIS, RLV_MENU, "", id);
        }
        else if (num == RELAY_RELEASED)
        {
            list parts = llParseStringKeepNulls(str, ["|"], []);
            integer released_count = (integer)llList2String(parts, 0);
            string afterwards = llList2String(parts, 1);

            if (afterwards != "menu" && afterwards != "none")
            {
                if (released_count == 0) send_message(id, "The relay had no restrictions to clear.");
                else send_message(id, "Released " + (string)released_count + " relay source(s).");
            }

            if (afterwards == "hub") llMessageLinked(LINK_THIS, RLV_MENU, "", id);
            else if (afterwards == "menu" || afterwards == "clear") open_dialog(id);
        }
        else if (num == CHAT_COMMAND)
        {
            list words = llParseString2List(llToLower(str), [" "], []);
            string what = llList2String(words, 1);
            string value = llList2String(words, 2);
            integer mode = llListFindList(["off", "ask", "auto"], [what]);
            integer setting_index = llListFindList(["helpless", "wearer"], [what]);

            if (llList2String(words, 0) != "relay" ||
                (mode == -1 && what != "clear" && (setting_index == -1 || (value != "on" && value != "off"))))
            {
                return;
            }

            // The same as the RLV menu: only while RLV is there
            if (llLinksetDataRead("$rlv_enabled") == "0" || llLinksetDataRead("$rlv_detected") != "1")
            {
                llMessageLinked(LINK_THIS, SAY_ERROR, "RLV isn't active.", id);
                return;
            }

            if (mode != -1)
            {
                if (set_mode(id, mode, "none"))
                {
                    send_message(id, "Relay → " + llList2String(["Off", "Ask", "Auto"], mode));
                }

                return;
            }

            g_no_menu = TRUE;

            if (what == "clear")
            {
                handle_menu(id, "Clear");
            }
            else
            {
                // Only press the button when it changes something
                string data_key = llList2String(["$relay_helpless", "$relay_wearer"], setting_index);
                string button = llList2String(["Helpless", "Wearer"], setting_index);
                integer is_on = (llLinksetDataRead(data_key) == "1");

                if (setting_index) is_on = (llLinksetDataRead(data_key) != "0");
                if (is_on != (value == "on")) handle_menu(id, button);
                is_on = (llLinksetDataRead(data_key) == "1");
                if (setting_index) is_on = (llLinksetDataRead(data_key) != "0");
                if (is_on == (value == "on")) send_message(id, button + " → " + value);
            }

            g_no_menu = FALSE;
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_ask_channel)
        {
            if (msg == "--") ask_wearer(g_ask_device);
            else send_answer(msg == "Allow");
        }
        else if (channel == g_menu_channel && id == g_menu_user)
        {
            if (has_access(id))
            {
                handle_menu(id, msg);
            }
            else
            {
                send_denied(id, "You don't have access to this collar.");
                llListenRemove(g_menu_listener);
                g_menu_listener = 0;
            }
        }
    }

    timer()
    {
        send_message(
            llGetOwner(), "A relay request timed out and was denied. The object can ask again in 2 minutes."
        );
        send_answer(-1);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER) llResetScript();
    }
}
