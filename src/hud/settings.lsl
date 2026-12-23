// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  settings.lsl
//
//  The Settings menu, the chat commands, and everything the HUD says.
//
//    Hide / Show   makes the worn collar invisible.
//    Allow Hide    the locked wearer can use Hide and Show, too.
//    Prefix        what a chat command starts with, for example "ab menu".
//    Channel       the channel for chat commands. Local chat always works.
//    Weldable      owners get the Weld button in the main menu.
//    Strict        the wearer only gets Close, Hide, Update and Animations.
//                  An owner turns it on, and the wearer has to agree.
//    Set Home      where the wearer stands now. The plugins use it.
//    Memory        how much memory every script uses.
//    Memory Limit  how much each script keeps free.
//    Import        takes over the settings of another HUD.
//
//  Chat commands: this is the only script that listens. It looks at the
//  prefix and who's talking, then does its own commands, or passes them on
//  to the plugin with that name, or to every script (CHAT_COMMAND).
//    Its own: settings | hide | show | allowhide on|off | sethome
//             prefix [new] | channel [new] | getauth | info
//
//  Messages: the other scripts send what they want to say here (SAY_...).
//  The HUD gets another name for a moment, so a message starts with ":".
//
//  Saved in linkset data:
//    $set_allow_hide, $set_weldable, $set_strict  "1" = on, "0" = off
//    $set_prefix, $set_channel, $set_mem (bytes)
//    $set_home  parcel id|parcel name|region|position
//    $hidden    "1" = the collar is invisible
//    $hud_name  the HUD's own name
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The HUD's name while it says something
string DENIED_NAME = ":";  // refusals
string ERROR_NAME  = ":";
string CHAT_NAME   = ":";
string LIST_NAME   = ":";  // Access → List

float   CONSENT_TIMEOUT      = 120.0;  // seconds for the wearer to agree to Weld or Strict
integer DEFAULT_CHANNEL      = 1;
integer MAX_PREFIX_LENGTH    = 8;
integer DEFAULT_MEMORY_LIMIT = 10;     // KB each script keeps free
integer MIN_MEMORY_LIMIT     = 8;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU = 1000;  // opens the main menu
integer SETTINGS_MENU    = 5000;  // opens this menu
integer WELD_ASK         = 5001;  // asks the wearer if id can weld the collar
integer WELD_ACCEPTED    = 5002;  // they said yes
integer IMPORT_SETTINGS  = 5003;  // handover.lsl asks the other HUD
integer CHAT_COMMAND     = 7000;  // a chat command, id = who said it
integer MEMORY_REPORT    = 9990;  // bytes to keep free, or "" to say the memory use
integer SAY_DENIED       = 9991;  // these say str to id. NULL_KEY = in local chat
integer SAY_ERROR        = 9993;
integer SAY_CHAT         = 9995;
integer SAY_LIST         = 9992;
integer SAY_IM           = 9994;  // an IM: "name\nmessage"

integer COLLAR_CHANNEL = -48120128;  // the worn collar, the same as in collar.lsl and main.lsl

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  DIVIDER         = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
integer RANK_OWNER      = 2;
integer NO_MEMORY_LIMIT = 192;  // KB, more than a script has

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu. The question uses the channel below it, the text box the one below that
integer g_menu_channel;
integer g_menu_listener;
key     g_menu_user;
integer g_page;     // 0 or 1
integer g_no_menu;  // a chat command: don't open the menu after it

// The text box
string  g_text_setting;  // "prefix", "channel", "memory limit" or "" = closed
integer g_no_menu_after_text;

// Asking the wearer about Weld or Strict
integer g_consent_listener;  // 0 = not asking
string  g_consent_what;      // "weld" or "strict"
key     g_consent_asker;

// Chat commands
integer g_command_channel;
integer g_command_listener;

integer g_is_im;  // send_as sends an IM instead of chat

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Says it under another name, then gives the HUD its own name back.
send_as(key id, string sender_name, string msg)
{
    string own_name = llGetObjectName();

    // A reset can have left the HUD with a borrowed name
    if (is_borrowed_name(own_name)) own_name = llLinksetDataRead("$hud_name");
    else if (own_name != llLinksetDataRead("$hud_name")) llLinksetDataWrite("$hud_name", own_name);
    llSetObjectName(sender_name);
    if (g_is_im) llInstantMessage(id, msg);
    else if (id == NULL_KEY) llSay(0, msg);
    else llRegionSayTo(id, 0, msg);
    if (own_name != "") llSetObjectName(own_name);
}

// to_wearer also tells the wearer.
send_message(key id, string msg, integer to_wearer)
{
    send_as(id, CHAT_NAME, msg);
    if (to_wearer && id != llGetOwner()) send_as(llGetOwner(), CHAT_NAME, msg);
}

// Tells someone they can't do that (settings.lsl says it).
send_denied(key id, string msg)
{
    send_as(id, DENIED_NAME, msg);
}

string get_mark(integer is_enabled)
{
    if (is_enabled) return "✔";
    return "✕";
}

integer is_borrowed_name(string name)
{
    string im_name = llLinksetDataRead("hud_as");
    return (name == DENIED_NAME ||
        name == ERROR_NAME ||
        name == LIST_NAME ||
        name == CHAT_NAME ||
        ((im_name != "") && (name == im_name)));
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
                (string)llGetFreeMemory() + ", limit " + (string)llGetMemoryLimit(),
            FALSE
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

// TRUE when id is the wearer and the collar is locked by someone else.
integer is_locked_wearer(key id)
{
    if (id != llGetOwner() || llLinksetDataRead("$lock_status") != "1") return FALSE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return FALSE;

    return (llSubStringIndex(users, ",2,") != -1 ||
        (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
        llLinksetDataRead("$captured") != "");
}

integer refuse_lower_rank(key id, string data_key)
{
    string needed = llLinksetDataRead(data_key);
    if (needed == "" || id == llGetOwner()) return FALSE;
    integer rank = (integer)needed;
    if (get_rank(id) >= rank) return FALSE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (rank > 0 &&
        llSubStringIndex(users, ",2,") == -1 &&
        (rank == 2 || llSubStringIndex(users, ",1,") == -1))
    {
        return FALSE;
    }

    send_denied(id, "Someone with a higher rank set this.");

    return TRUE;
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

// Prefix, Channel, Set Home and Memory Limit: only owners, and the wearer while the collar doesn't hold
// them.
integer refuse_change(key id)
{
    if (is_locked_wearer(id)) send_denied(id, "The collar is locked tight.");
    else if (id == llGetOwner() || get_rank(id) == RANK_OWNER) return FALSE;
    else send_denied(id, "Only an owner can do that.");
    return TRUE;
}

// TRUE when someone else than the wearer is an owner.
integer has_other_owner()
{
    // Leave out the wearer's own entry
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    integer i = llSubStringIndex(users, "," + (string)llGetOwner() + ",2,");
    if (i != -1) users = llDeleteSubString(users, i + 1, i + 39);

    return (llSubStringIndex(users, ",2,") != -1);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// On, unless it was turned off.
integer is_on(string data_key)
{
    return (llLinksetDataRead(data_key) != "0");
}

integer is_hidden()
{
    return (llLinksetDataRead("$hidden") == "1");
}

set_hidden(integer should_hide)
{
    llLinksetDataWrite("$hidden", (string)should_hide);

    // A new HUD that isn't set up yet leaves the collar to the old one
    if ((llLinksetDataRead("$ho_done") == "1") || !llGetAttached())
    {
        llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, "hide|" + (string)should_hide);
    }
}

// The first two letters of the wearer's username, until it's changed.
string get_prefix()
{
    string saved_prefix = llLinksetDataRead("$set_prefix");
    if (saved_prefix == "") saved_prefix = llGetSubString(llGetUsername(llGetOwner()), 0, 1);

    return saved_prefix;
}

string get_memory_limit()
{
    integer kb = (integer)llLinksetDataRead("$set_mem") / 1024;
    if (kb >= NO_MEMORY_LIMIT) return "none";

    return (string)kb + " KB free";
}

listen_commands()
{
    llListenRemove(g_command_listener);
    g_command_channel = (integer)llLinksetDataRead("$set_channel");
    if (g_command_channel == 0) g_command_channel = DEFAULT_CHANNEL;
    g_command_listener = llListen(g_command_channel, "", NULL_KEY, "");
}

// setting is "prefix", "channel" or "memory limit".
change_text_setting(key id, string setting, string value)
{
    if (refuse_change(id)) return;
    value = llToLower(llStringTrim(value, STRING_TRIM));
    string error = "The channel must be a number from 1 to 2147483646.";
    if (setting == "prefix")
    {
        error = "The prefix must be one word of up to " + (string)MAX_PREFIX_LENGTH + " letters.";

        if (value == "reset")
        {
            llLinksetDataDelete("$set_prefix");
            error = "";
        }
        else if (value != "" &&
            llSubStringIndex(value, " ") == -1 &&
            llStringLength(value) <= MAX_PREFIX_LENGTH)
        {
            llLinksetDataWrite("$set_prefix", value);
            error = "";
        }

        value = get_prefix();
    }
    else if (setting == "memory limit")
    {
        error = "The memory limit must be a number from " + (string)MIN_MEMORY_LIMIT +
            " to 64 (KB kept free), or blank for no limits.";
        integer limit = (integer)value;
        if (value == "" || value == "0" || value == "none") limit = NO_MEMORY_LIMIT;
        else if ((string)limit != value || limit < MIN_MEMORY_LIMIT || limit > 64) limit = 0;

        if (limit)
        {
            // Every script sets its new limit now
            llLinksetDataWrite("$set_mem", (string)(limit * 1024));
            llMessageLinked(LINK_THIS, MEMORY_REPORT, (string)(limit * 1024), NULL_KEY);
            error = "";
        }

        value = get_memory_limit();
    }
    else
    {
        integer new_channel = (integer)value;
        if ((string)new_channel == value && new_channel > 0 && new_channel < DEBUG_CHANNEL)
        {
            llLinksetDataWrite("$set_channel", value);
            listen_commands();
            error = "";
        }
    }

    if (error != "")
    {
        send_as(id, ERROR_NAME, error);
        return;
    }

    string result = "Command " + setting + " → " + value;
    if (setting == "memory limit") result = "Memory limit → " + value;
    send_message(id, result, TRUE);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ASKING THE WEARER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// what is "weld" or "strict". One question at a time.
ask_consent(string what, key asker)
{
    if (g_consent_listener)
    {
        string busy_text = "The wearer is answering something else. Try again in a moment.";
        if (asker == llGetOwner())
        {
            busy_text = "You're already being asked something. Answer it, or try again in a moment.";
        }

        send_as(asker, ERROR_NAME, busy_text);
        return;
    }

    g_consent_what = what;
    g_consent_asker = asker;
    g_consent_listener = llListen(g_menu_channel - 1, "", llGetOwner(), "");
    llSetTimerEvent(CONSENT_TIMEOUT);
    if (asker != llGetOwner()) send_message(asker, "Asking the wearer…", FALSE);
    string asker_link = "secondlife:///app/agent/" + (string)asker + "/about";
    string question = asker_link +
        " wants to weld your collar. A welded collar can't be unlocked until an owner uses an unwelder. Allow it?";

    if (asker == llGetOwner())
    {
        question = "You're about to weld your own collar. A welded collar can't be unlocked until an owner uses an unwelder. Are you sure?";
    }

    if (what == "strict")
    {
        question = asker_link +
            " wants to turn on Strict. Your main menu will only show Animations, Hide and Update, and only someone else can turn it off in Settings. Allow it?";
    }

    llDialog(llGetOwner(), "\n" + question + "\n", ["Yes", "No", "Close"], g_menu_channel - 1);
}

handle_consent(string msg)
{
    llListenRemove(g_consent_listener);
    g_consent_listener = 0;
    llSetTimerEvent(0.0);
    string what = "the weld.";
    if (g_consent_what == "strict") what = "Strict.";

    if (msg != "Yes")
    {
        if (g_consent_asker != llGetOwner())
        {
            send_message(g_consent_asker, "The wearer declined " + what, FALSE);
        }
        else
        {
            // The question replaced their own menu, so open it again
            llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", g_consent_asker);
        }

        return;
    }

    if (g_consent_asker != llGetOwner())
    {
        send_message(g_consent_asker, "The wearer accepted " + what, FALSE);
    }

    // main.lsl looks at everything again, then welds
    if (g_consent_what == "weld")
    {
        llMessageLinked(LINK_THIS, WELD_ACCEPTED, "", g_consent_asker);
    }
    else if (get_rank(g_consent_asker) == RANK_OWNER)
    {
        // They can have lost their access in the meantime
        llLinksetDataWrite("$set_strict", "1");
        llLinksetDataWrite("$rank:strict_menu", (string)get_rank(g_consent_asker));
    }

    return;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string get_description()
{
    string top = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Settings\n\n";
    string bottom = "\n\n" + DIVIDER + "\nChoose a setting to change.";

    if (g_page)
    {
        string home_name = llGetSubString(
            llList2String(llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []), 1), 0, 23
        );
        if (home_name == "") home_name = "not set";
        return top + "▸ Home → " + home_name + "\n▸ Memory Limit → " + get_memory_limit() + bottom;
    }

    return top +
        "▸ Appearance\n" +
        "  ↳ Hidden → " + get_mark(is_hidden()) + "\n" +
        "  ↳ Allow Hide → " + get_mark(is_on("$set_allow_hide")) + "\n\n" +
        "▸ Control\n" +
        "  ↳ Weldable → " + get_mark(llLinksetDataRead("$set_weldable") == "1") + "\n" +
        "  ↳ Strict → " + get_mark(llLinksetDataRead("$set_strict") == "1") + "\n\n" +
        "▸ Commands\n" +
        "  ↳ Prefix → " + get_prefix() + "\n" +
        "  ↳ Channel → " + (string)g_command_channel + bottom;
}

list build_buttons(key id)
{
    if (g_page)
    {
        string memory_button = "--";
        string import_button = "--";

        if (id == llGetOwner())
        {
            memory_button = "Memory";
            import_button = "Import";
        }

        return [
            "Back", "◀", "--",
            import_button, "--", "--",
            "Set Home", memory_button, "Memory Limit",
            "--", "--", "--"
        ];
    }

    string hide_button = "Hide";
    if (is_hidden()) hide_button = "Show";

    return [
        "Back", "--", "▶",
        hide_button, "Allow Hide", "Prefix",
        "Weldable", "Strict", "Channel",
        "--", "--", "--"
    ];
}

open_dialog(key id)
{
    if (g_no_menu) return;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_text_setting = "";
    llDialog(id, get_description(), build_buttons(id), g_menu_channel);
}

open_text_box(key id, string setting, integer no_menu)
{
    // The text box answers on its own channel, so an old dialog isn't read as text
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel - 2, "", id, "");
    g_menu_user = id;
    g_text_setting = setting;
    g_no_menu_after_text = no_menu;
    string description = "\n▸ Prefix → " + get_prefix() + "\n\nType the new prefix: one word of up to " +
        (string)MAX_PREFIX_LENGTH + " letters, or reset.";
    if (setting == "channel")
    {
        description = "\n▸ Channel → " + (string)g_command_channel +
            "\n\nType the new channel: 1 to 2147483646.";
    }
    else if (setting == "memory limit")
    {
        description = "\n▸ Memory Limit → " + get_memory_limit() +
            "\n\nEach script's limit is what it uses plus the KB you type (" + (string)MIN_MEMORY_LIMIT +
            " to 64, normally " + (string)DEFAULT_MEMORY_LIMIT +
            "). More is safer, less shows less memory.\n\nLeave it blank for no limits.";
    }

    llTextBox(id, description, g_menu_channel - 2);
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
        llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", id);
        return;
    }

    if (msg == "▶" || msg == "◀")
    {
        g_page = (msg == "▶");
    }
    else if (msg == "Hide" || msg == "Show")
    {
        if (is_locked_wearer(id) && !is_on("$set_allow_hide")) send_denied(id, "Allow Hide is off.");
        else set_hidden(msg == "Hide");
    }
    else if (msg == "Allow Hide")
    {
        if (is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
        }
        else if (is_on("$set_allow_hide"))
        {
            llLinksetDataWrite("$set_allow_hide", "0");
            llLinksetDataWrite("$rank:hide", (string)get_rank(id));
        }
        else if (!refuse_lower_rank(id, "$rank:hide"))
        {
            llLinksetDataWrite("$set_allow_hide", "1");
            llLinksetDataDelete("$rank:hide");
        }
    }
    else if (msg == "Weldable")
    {
        if (is_locked_wearer(id)) send_denied(id, "The collar is locked tight.");
        else llLinksetDataWrite("$set_weldable", (string)(llLinksetDataRead("$set_weldable") != "1"));
    }
    else if (msg == "Strict")
    {
        // Someone else turns it on, and the wearer has to agree
        if (id == llGetOwner())
        {
            send_denied(id, "Only someone else can change Strict.");
        }
        else if (llLinksetDataRead("$set_strict") != "1")
        {
            if (get_rank(id) != RANK_OWNER) send_denied(id, "Only an owner can turn on Strict.");
            else ask_consent("strict", id);
        }
        else if (!refuse_lower_rank(id, "$rank:strict_menu"))
        {
            llLinksetDataDelete("$set_strict");
            llLinksetDataDelete("$rank:strict_menu");
        }
    }
    else if (msg == "Memory" && id == llGetOwner())
    {
        // Every script answers with its own numbers
        llMessageLinked(LINK_THIS, MEMORY_REPORT, "", id);
    }
    else if (msg == "Import" && id == llGetOwner())
    {
        if (llLinksetDataRead("$lock_status") == "1")
        {
            send_denied(id, "Unlock the collar first.");
        }
        else if (llLinksetDataRead("$auth_users") != "")
        {
            send_denied(id, "This HUD has people on its access list. Press Import on the new HUD.");
        }
        else
        {
            llMessageLinked(LINK_THIS, IMPORT_SETTINGS, "", id);

            // The other HUD asks its question now
            return;
        }
    }
    else if (msg == "Set Home")
    {
        // A "|" would break the saved text
        if (!refuse_change(id))
        {
            vector position = llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
            list parcel = llGetParcelDetails(position, [PARCEL_DETAILS_ID, PARCEL_DETAILS_NAME]);
            string parcel_name = llDumpList2String(
                llParseStringKeepNulls(llList2String(parcel, 1), ["|"], []), "/"
            );

            llLinksetDataWrite(
                "$set_home",
                llList2String(parcel, 0) + "|" + parcel_name + "|" + llGetRegionName() + "|" +
                    (string)position
            );
            send_message(id, "Home → " + parcel_name + ", " + llGetRegionName(), TRUE);
        }
    }
    else if (msg == "Prefix" || msg == "Channel" || msg == "Memory Limit")
    {
        if (!refuse_change(id))
        {
            open_text_box(id, llToLower(msg), FALSE);
            return;
        }
    }

    open_dialog(id);
}

// For the chat commands: does what the button does, without a menu.
press_button(key id, string button)
{
    g_no_menu = TRUE;
    handle_menu(id, button);
    g_no_menu = FALSE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CHAT COMMANDS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_chat_command(integer channel, key id, string msg)
{
    // The old HUD is still worn and in charge
    if (llLinksetDataRead("$ho_beside") != "") return;
    string prefix = get_prefix();
    if (prefix == "" || llSubStringIndex(llToLower(msg), prefix) != 0 || llGetAgentSize(id) == ZERO_VECTOR)
    {
        return;
    }

    // In local chat a space has to come after the prefix, or normal words would be commands
    if ((channel == 0) && (llGetSubString(msg, llStringLength(prefix), llStringLength(prefix)) != " "))
    {
        return;
    }

    list words = llParseString2List(llDeleteSubString(msg, 0, llStringLength(prefix) - 1), [" "], []);
    msg = llDumpList2String(words, " ");
    words = llParseString2List(llToLower(msg), [" "], []);
    string word = llList2String(words, 0);
    string value = llDumpList2String(llDeleteSubList(words, 0, 0), " ");
    if (word == "") return;

    // These also work for the locked wearer: Run Away, a break, and how long the lockdown still takes
    integer is_allowed_locked = (((word == "capture") && (llLinksetDataRead("$captured") != "")) ||
        ((word == "antiafk") &&
            ((llList2String(words, 1) == "break") || (llList2String(words, 1) == "back"))) ||
        ((word == "timer") && (llLinksetDataRead("$timer_now") != "")));

    // In local chat it can be a normal sentence, so say nothing there
    if (!has_access(id) && !(is_allowed_locked && word == "capture" && id == llGetOwner()))
    {
        if (channel) send_denied(id, "You don't have access to this collar.");
        return;
    }

    // Strict leaves only what their menu has
    if (id == llGetOwner() &&
        llLinksetDataRead("$set_strict") == "1" &&
        has_other_owner() &&
        !is_allowed_locked &&
        llListFindList(
            [
                "menu", "hide", "show", "update", "animations", "pose", "stop", "park", "unpark", "layers",
                "poselock", "up", "down"
            ],
            [word]
        ) == -1)
    {
        if (channel) send_denied(id, "Strict is on.");
        return;
    }

    // A plugin gets its own commands, by the name of its script
    string plugin_link = "";
    if (word == "capture") plugin_link = "8300";
    integer i = llGetInventoryNumber(INVENTORY_SCRIPT);
    while (i--)
    {
        string script = llGetInventoryName(INVENTORY_SCRIPT, i);
        if (llToLower(script) == "*" + word)
        {
            plugin_link = llLinksetDataRead("plugin_" + llDeleteSubString(script, 0, 0) + "_channel");
        }
    }

    if (plugin_link != "")
    {
        if (is_locked_wearer(id) && !is_allowed_locked)
        {
            send_denied(id, "The collar is locked tight.");
        }
        else
        {
            llMessageLinked(
                LINK_THIS,
                (integer)plugin_link,
                llDumpList2String(llDeleteSubList(llParseString2List(msg, [" "], []), 0, 0), " "),
                id
            );
        }

        return;
    }

    // This script's own commands
    if (value == "" && word == "settings")
    {
        g_page = 0;
        open_dialog(id);
    }
    else if (value == "" && (word == "hide" || word == "show"))
    {
        press_button(id, llList2String(["Hide", "Show"], word == "show"));
    }
    else if (word == "allowhide" && (value == "on" || value == "off"))
    {
        if ((value == "on") != is_on("$set_allow_hide")) press_button(id, "Allow Hide");

        if ((value == "on") == is_on("$set_allow_hide"))
        {
            send_message(id, "Allow Hide → " + value, FALSE);
        }
    }
    else if (value == "" && word == "sethome")
    {
        press_button(id, "Set Home");
    }
    else if ((word == "prefix" || word == "channel") && value == "")
    {
        if (!refuse_change(id)) open_text_box(id, word, TRUE);
    }
    else if (word == "prefix" || word == "channel")
    {
        change_text_setting(id, word, value);
    }
    else if (value == "" && word == "getauth")
    {
        send_message(
            id,
            "Your access → " + llList2String(["guest", "wearer", "trust", "owner"], get_rank(id) + 1),
            FALSE
        );
    }
    else if (value == "" && word == "info")
    {
        send_message(
            id,
            "\n▸ " + llLinksetDataRead("$item_name") + "\n▸ Version → " +
                llLinksetDataRead("$item_version") +
                "\n▸ Prefix → " + prefix + "\n▸ Channel → " + (string)g_command_channel,
            FALSE
        );
    }
    else
    {
        // The rest is for the other scripts
        llMessageLinked(LINK_THIS, CHAT_COMMAND, msg, id);
    }

    return;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        // A reset can have left the HUD with a borrowed name
        string name = llGetObjectName();
        if (is_borrowed_name(name) && llLinksetDataRead("$hud_name") != "")
        {
            llSetObjectName(llLinksetDataRead("$hud_name"));
        }

        if (llLinksetDataRead("$set_mem") == "")
        {
            llLinksetDataWrite("$set_mem", (string)(DEFAULT_MEMORY_LIMIT * 1024));
        }

        llListen(0, "", NULL_KEY, "");
        listen_commands();
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == SAY_DENIED)
        {
            send_denied(id, str);
            return;
        }

        if (num == SAY_ERROR)
        {
            send_as(id, ERROR_NAME, str);
            return;
        }

        if (num == SAY_LIST)
        {
            send_as(id, LIST_NAME, str);
            return;
        }

        if (num == SAY_CHAT)
        {
            send_as(id, CHAT_NAME, str);
            return;
        }

        if (num == SAY_IM)
        {
            // A plugin sends an IM under its own name
            integer line_end = llSubStringIndex(str, "\n");
            string sender_name = llGetSubString(str, 0, line_end - 1);
            if (line_end < 1) return;

            if (llLinksetDataRead("hud_as") != sender_name)
            {
                llLinksetDataWrite("hud_as", sender_name);
            }

            g_is_im = TRUE;
            send_as(id, sender_name, llDeleteSubString(str, 0, line_end));
            g_is_im = FALSE;
            return;
        }

        if (num == MEMORY_REPORT)
        {
            report_memory(str);

            if (str == "")
            {
                // What Second Life counts for the whole HUD
                llSleep(1.0);
                list memory_details = llGetObjectDetails(
                    llGetKey(), [OBJECT_SCRIPT_MEMORY, OBJECT_TOTAL_SCRIPT_COUNT]
                );
                send_message(
                    llGetOwner(),
                    "The HUD's " + (string)llList2Integer(memory_details, 1) + " scripts → " +
                        (string)(llList2Integer(memory_details, 0) / 1024) +
                        " KB allocated (their limits together)",
                    FALSE
                );
            }

            return;
        }

        if (num == WELD_ASK)
        {
            ask_consent("weld", id);
            return;
        }

        if (num == SETTINGS_MENU)
        {
            g_page = 0;
            open_dialog(id);
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_menu_channel - 1)
        {
            handle_consent(msg);
            return;
        }

        if (channel == 0 || channel == g_command_channel)
        {
            handle_chat_command(channel, id, msg);
            return;
        }

        if ((channel != g_menu_channel && channel != g_menu_channel - 2) || id != g_menu_user)
        {
            return;
        }

        if (!has_access(id))
        {
            send_denied(id, "You don't have access to this collar.");
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            return;
        }

        if (channel == g_menu_channel - 2)
        {
            if (g_text_setting == "") return;

            // The answer of the text box
            string setting = g_text_setting;
            g_text_setting = "";
            change_text_setting(id, setting, msg);
            if (!g_no_menu_after_text) open_dialog(id);
            return;
        }

        g_text_setting = "";
        handle_menu(id, msg);
    }

    on_rez(integer start_number)
    {
        // Taken off while it had a borrowed name
        if (is_borrowed_name(llGetObjectName()) && llLinksetDataRead("$hud_name") != "")
        {
            llSetObjectName(llLinksetDataRead("$hud_name"));
        }
    }

    timer()
    {
        // The wearer didn't answer
        llSetTimerEvent(0.0);
        llListenRemove(g_consent_listener);
        g_consent_listener = 0;

        if (g_consent_asker != llGetOwner())
        {
            send_message(g_consent_asker, "The wearer didn't answer. Nothing changed.", FALSE);
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with the default settings
            llLinksetDataDelete("$hidden");
            llLinksetDataDeleteFound("^\\$set_", "");
            llResetScript();
        }
    }
}
