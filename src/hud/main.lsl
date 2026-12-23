// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  main.lsl
//
//  The main menu, opened by touching the HUD or the worn collar.
//
//  access.lsl says what the toucher may do. Every button is then handed to
//  the script it belongs to. This script itself looks after:
//
//    Lock     locks the collar, with the rank of who locked it.
//    Weld     locks it for good, until an owner uses the unwelder on it.
//    Plugins  a button for every script in the HUD whose name starts
//             with "*".
//    Update   sends Aresia again from the update server (needs an experience).
//    Strict   the wearer only gets Close, Hide, Update and Animations.
//    Collar   talks to the worn collar (collar.lsl).
//
//  Someone without access gets the offer to capture the wearer instead,
//  while capture.lsl is in the HUD.
//
//  Resetting this script while the collar is unlocked wipes every setting
//  and resets the other scripts (see WIPE_ON_RESET).
//
//  Chat: menu | plugins | help | lock | unlock | weld | update
//
//  Saved in linkset data:
//    $lock_status   "1" = locked, $rank:lock = the rank of who did it
//                   (none for the wearer's own lock)
//    $welded        "1" = welded
//    $item_name, $item_version  what the menus show
//    $collar_key, $collar_point  the worn collar and its leash point
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  SYSTEM_NAME    = "Aresia";  // shown in the menus
string  SYSTEM_VERSION = "1.0.1";
integer WIPE_ON_RESET  = TRUE;      // FALSE = a reset keeps every setting

// Updates. This script has to be saved with Use Experience ticked for them
string PRODUCT_KEY        = "aresia_collar";           // the experience data with the newest version
string WEBSITE_KEY        = "aresia_website";          // the experience data with the website's address
string REDELIVERY_URL_KEY = "aresia_updater_service";  // the experience data with the server's address

// Every script gets a memory limit of what it uses + what Settings → Memory Limit says
float MEMORY_FIRST_CHECK    = 60.0;  // seconds after a login or a reset
float MEMORY_CHECK_INTERVAL = 600.0;

string MAIN_HELP_NOTECARD    = "~Main_Help";
string PLUGINS_HELP_NOTECARD = "~Plugins_Help";
string CAPTURE_SCRIPT        = "!capture";  // its name in the HUD

// Played by the worn collar, or by the HUD while no collar is worn.
// OpenCollar's lock_015_01 and lock_015_02 (CC BY-SA 4.0, Wendy Starfall)
integer USE_LOCK_SOUNDS = TRUE;
key     LOCK_SOUND      = "dec9fb53-0fef-29ae-a21d-b3047525d312";
key     UNLOCK_SOUND    = "82fa6d06-b494-f97c-2908-84009380c8d1";
float   LOCK_VOLUME     = 1.0;
float   UNLOCK_VOLUME   = 1.0;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU = 1000;      // opens this menu
integer ACCESS_MENU      = 2000;      // these open the other menus
integer RLV_MENU         = 3000;
integer ANIM_MENU        = 4000;
integer SETTINGS_MENU    = 5000;
integer LEASH_MENU       = 23274274;  // "guest" = the holder, who has no access
integer CAPTURE_LINK     = 8300;      // "" opens the Capture menu
integer CAPTURE_ACTION   = 8301;      // "touch" = id has no access. "lock" or "unlock[:rank]" from capture and Timer

integer ACCESS_AUTH_CHECK          = 2001;      // asks access.lsl what access id has
integer ACCESS_AUTH_CHECK_RESPONSE = 2002;      // "access|public|" + what was asked
integer WELD_ASK                   = 5001;      // settings.lsl asks the wearer if id can weld the collar
integer WELD_ACCEPTED              = 5002;      // they said yes
integer RLV_TOGGLE                 = 3003;      // RLV was turned on ("1") or off ("0")
integer RLV_CHECKED                = 3004;      // the RLV check is done
integer COLLAR_SYNC                = 6000;      // the worn collar said hello, id = its key
integer CHAT_COMMAND               = 7000;      // a chat command, id = who said it
integer MEMORY_REPORT              = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                 = 9991;      // settings.lsl says these to id
integer SAY_ERROR                  = 9993;
integer SAY_CHAT                   = 9995;
integer REFRESH_BASE_RESTRICTIONS  = 83282041;  // rlv_core.lsl sends the restrictions again

integer COLLAR_CHANNEL = -48120128;  // the worn collar, the same as in collar.lsl, settings.lsl and leash_cfg.lsl

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ACCESS_NONE    = -1;
integer ACCESS_BLOCKED = 0;
integer ACCESS_TRUST   = 1;
integer ACCESS_OWNER   = 2;

// What the person with the menu can't do (g_menu_limits)
integer LIMITS_WEARER        = 1;
integer LIMITS_WEARER_PUBLIC = 3;  // the same, while Public is on
integer LIMITS_TRUST         = 5;  // no Access menu

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The buttons that change
integer LOCK_BUTTON   = 6;
integer WELD_BUTTON   = 7;
integer UPDATE_BUTTON = 10;

list g_menu_buttons = [
    "Close", "Plugins", "Help",
    "Access", "--", "Settings",
    "Lock", "--", "RLV",
    "Leash", "--", "Animations"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu
integer g_menu_channel;
integer g_menu_listener;
integer g_is_plugins_page;
integer g_plugin_page;
integer g_open_plugins_page;    // the chat command: open it once access.lsl answered
integer g_no_menu;              // a chat command: don't open the menu after it
integer g_access_check_number;  // 0 = not asking access.lsl anything
integer g_menu_limits;

integer g_is_locked;

// The update server
integer g_experience_is_working = TRUE;
key     g_version_query;
key     g_website_query;
key     g_redelivery_query;
key     g_redelivery_request;
string  g_website;  // "" = no website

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

// Tells someone something went wrong (settings.lsl says it).
send_error(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_ERROR, msg, id);
}

give_help(key id, string notecard)
{
    if (llGetInventoryType(notecard) == INVENTORY_NOTECARD) llGiveInventory(id, notecard);
    else send_error(id, "The " + notecard + " notecard is missing from the HUD.");
}

// TRUE when RLV is on in the menu and the viewer has it.
integer is_rlv_active()
{
    return (llLinksetDataRead("$rlv_enabled") != "0" && llLinksetDataRead("$rlv_detected") == "1");
}

// With a link to the website when there is one.
string get_system_name()
{
    if (g_website == "") return SYSTEM_NAME;
    return "[" + g_website + " " + SYSTEM_NAME + "]";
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

// TRUE when the person with the menu is the wearer, locked by someone else.
integer is_locked_wearer()
{
    return ((g_menu_limits == LIMITS_WEARER || g_menu_limits == LIMITS_WEARER_PUBLIC) && g_is_locked);
}

// TRUE when Strict limits id's menu. Without another owner Strict turns itself off, or nobody could.
integer is_strict(key id)
{
    if (id != llGetOwner() || llLinksetDataRead("$set_strict") != "1") return FALSE;

    // Leave out the wearer's own entry
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    integer i = llSubStringIndex(users, "," + (string)id + ",2,");
    if (i != -1) users = llDeleteSubString(users, i + 1, i + 39);
    if (llSubStringIndex(users, ",2,") != -1) return TRUE;
    llLinksetDataDelete("$set_strict");
    llLinksetDataDelete("$rank:strict_menu");

    return FALSE;
}

// access.lsl answers, and handle_access_answer opens the menu.
request_access(key id)
{
    g_open_plugins_page = FALSE;
    g_access_check_number = 1 + llFloor(llFrand(999998.0));
    llMessageLinked(LINK_SET, ACCESS_AUTH_CHECK, (string)g_access_check_number, id);
}

handle_access_answer(key id, string str)
{
    list parts = llParseStringKeepNulls(str, ["|"], []);

    if (llList2Integer(parts, 2) != g_access_check_number) return;
    g_access_check_number = 0;

    integer access = llList2Integer(parts, 0);
    integer is_public = llList2Integer(parts, 1);

    integer limits = 0;

    if (access == ACCESS_BLOCKED)
    {
        // Captured, with Menu Block: they only get Capture
        if (id == llGetOwner() && llLinksetDataRead("$captured") != "")
        {
            llMessageLinked(LINK_THIS, CAPTURE_LINK, "", id);
        }
        else
        {
            send_denied(id, "You're blocked from this collar.");
        }

        return;
    }

    if (id == llGetOwner() && access != ACCESS_OWNER)
    {
        limits = LIMITS_WEARER;
        if (is_public) limits = LIMITS_WEARER_PUBLIC;
    }
    else if (access == ACCESS_NONE)
    {
        // The holder gets the Leash menu, so they can let go of the leash
        if ((string)id == llLinksetDataRead("$leash_holder"))
        {
            llMessageLinked(LINK_THIS, LEASH_MENU, "guest", id);
            return;
        }

        // Anyone else gets the offer to capture the wearer
        if (llGetInventoryType(CAPTURE_SCRIPT) == INVENTORY_SCRIPT)
        {
            llMessageLinked(LINK_THIS, CAPTURE_ACTION, "touch", id);
            return;
        }

        send_denied(id, "You don't have access to this collar.");
        return;
    }
    else if (access == ACCESS_TRUST)
    {
        limits = LIMITS_TRUST;
    }

    g_menu_limits = limits;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    if (g_open_plugins_page) handle_menu("Plugins", id);
    else open_dialog(id, FALSE);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THE WORN COLLAR
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

send_to_collar(string msg)
{
    // A new HUD that isn't set up yet leaves the collar to the old one
    if (llGetAttached() && (llLinksetDataRead("$ho_done") != "1")) return;
    llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, msg);
}

// The worn collar is another object, so it's looked up each time.
integer is_collar_worn()
{
    return (llList2Integer(
        llGetObjectDetails((key)llLinksetDataRead("$collar_key"), [OBJECT_ATTACHED_POINT]), 0
    ) != 0);
}

send_lock_status(integer rlv_on)
{
    send_to_collar("lock|" + (string)g_is_locked + "|" + (string)rlv_on);
}

play_sound(string sound, float volume)
{
    if (!USE_LOCK_SOUNDS || (sound == "") || (sound == NULL_KEY)) return;
    if (is_collar_worn()) send_to_collar("sound|" + sound + "|" + (string)volume);
    else llPlaySound(sound, volume);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LOCK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// id is who did it, and gets the menu afterwards.
set_lock(integer is_locked, key id)
{
    g_is_locked = is_locked;

    string sound = UNLOCK_SOUND;
    float volume = UNLOCK_VOLUME;

    if (is_locked)
    {
        sound = LOCK_SOUND;
        volume = LOCK_VOLUME;
        llLinksetDataWrite("$lock_status", "1");

        // The wearer's own lock has no rank, so anyone can unlock it
        if (id == llGetOwner()) llLinksetDataDelete("$rank:lock");
        else llLinksetDataWrite("$rank:lock", (string)get_rank(id));
    }
    else
    {
        llLinksetDataWrite("$lock_status", "0");
        llLinksetDataDelete("$rank:lock");
    }

    // The collar can't be taken off while it's locked
    send_lock_status(is_rlv_active());
    if (g_is_locked) llLinksetDataWrite("rlv_req:dialogs", "detach");
    else llLinksetDataWrite("rlv_req:dialogs", "");
    llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", "");

    play_sound(sound, volume);
    if (is_locked && !g_no_menu) request_access(id);
    else open_dialog(id, FALSE);
}

// Tells the wearer who locked or unlocked the collar.
tell_wearer_lock(key id)
{
    if (id != llGetOwner())
    {
        send_message(
            llGetOwner(),
            "secondlife:///app/agent/" + (string)id + "/about " +
                llList2String(["unlocked", "locked"], g_is_locked) + " your collar."
        );
    }
}

// TRUE while an owner's Timer keeps the collar locked.
integer is_owner_lockdown()
{
    return (llGetInventoryType("*timer") == INVENTORY_SCRIPT &&
        llList2String(llParseStringKeepNulls(llLinksetDataRead("$timer_now"), ["|"], []), 5) == "2");
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UPDATES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

check_version()
{
    if (llGetExperienceDetails(NULL_KEY) != [])
    {
        g_version_query = llReadKeyValue(PRODUCT_KEY);
        g_website_query = llReadKeyValue(WEBSITE_KEY);
    }
    else
    {
        g_experience_is_working = FALSE;
        g_website = "";
        llLinksetDataWrite("$item_version", SYSTEM_VERSION + " " + "(Updates offline)");
        g_menu_buttons = llListReplaceList(g_menu_buttons, ["--"], UPDATE_BUTTON, UPDATE_BUTTON);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// FACTORY RESET
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Wipes all linkset data and resets every other script. Not while locked or captured.
factory_reset()
{
    if (llLinksetDataRead("$lock_status") == "1" || llLinksetDataRead("$captured") != "") return;

    // RLV still has everything from before, so clear that first
    if (llGetAttached() &&
        llLinksetDataRead("$rlv_enabled") != "0" &&
        llLinksetDataRead("$rlv_detected") != "0")
    {
        llOwnerSay("@clear");
        llOwnerSay("@adjustheight:1;0;0.0=force");
    }

    string old_pose = llLinksetDataRead("$anim_pose");
    llLinksetDataReset();

    // anim.lsl stops the old pose
    if (old_pose == "") old_pose = "-";
    llLinksetDataWrite("$anim_stop", old_pose);

    string this_script = llGetScriptName();
    integer i = llGetInventoryNumber(INVENTORY_SCRIPT);
    while (i--)
    {
        string script = llGetInventoryName(INVENTORY_SCRIPT, i);
        if (script != this_script) llResetOtherScript(script);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id, integer is_plugins_page)
{
    if (g_no_menu) return;
    g_is_plugins_page = is_plugins_page;

    integer is_welded = (llLinksetDataRead("$welded") == "1");
    string lock_text = "Unlocked";
    string lock_button = "Lock";

    if (g_is_locked)
    {
        lock_text = "Locked";
        lock_button = "Unlock";
    }

    if (is_welded)
    {
        lock_text = "Welded";
        lock_button = "--";
    }

    string title = get_system_name();
    string footer = "Select 'Help' to view the documentation.";

    if (LIMITS_WEARER == g_menu_limits && g_is_locked)
    {
        footer = "Currently locked tight without public access.";
    }
    else if (LIMITS_WEARER_PUBLIC == g_menu_limits && g_is_locked)
    {
        footer = "Currently locked tight and vulnerable to the public.";
    }

    // Weld is for owners, while Weldable is on and the collar is worn
    string weld_button = "--";
    if (!is_welded && get_rank(id) == 2 && llLinksetDataRead("$set_weldable") == "1" && is_collar_worn())
    {
        weld_button = "Weld";
    }

    list buttons = llListReplaceList(
        llListReplaceList(g_menu_buttons, [lock_button], LOCK_BUTTON, LOCK_BUTTON),
        [weld_button],
        WELD_BUTTON,
        WELD_BUTTON
    );
    if (id != llGetOwner())
    {
        buttons = llListReplaceList(buttons, ["--"], UPDATE_BUTTON, UPDATE_BUTTON);
    }
    else if (is_strict(id))
    {
        // Strict: only these buttons are left
        string hide_button = "Hide";
        if (llLinksetDataRead("$hidden") == "1") hide_button = "Show";
        string update_button = "--";
        if (llList2String(g_menu_buttons, UPDATE_BUTTON) == "Update") update_button = "Update";
        buttons = [
            "Close", hide_button, "--",
            "--", "--", "--",
            "--", "--", "--",
            "--", update_button, "Animations"
        ];
    }

    string status = "▸ Status\n" +"  ↳ " + lock_text;

    // The Plugins page
    if (is_plugins_page)
    {
        title = "Plugins";
        footer = "Choose a plugin to open its menu.";
        buttons = [
            "Back", "--", "--",
            "--", "--", "--",
            "--", "--", "--",
            "--", "--", "Help"
        ];

        // Every script whose name starts with "*" is a plugin
        list button_places = [6, 7, 8, 3, 4, 5];
        list plugin_names;
        integer count = llGetInventoryNumber(INVENTORY_SCRIPT);
        integer i;

        for (i = 0; i < count; ++i)
        {
            string script = llGetInventoryName(INVENTORY_SCRIPT, i);
            if (llGetSubString(script, 0, 0) == "*")
            {
                string plugin_name = llLinksetDataRead("plugin_" + llGetSubString(script, 1, -1));
                if (plugin_name != "") plugin_names += [plugin_name];
            }
        }

        integer plugin_count = llGetListLength(plugin_names);
        integer pages = (plugin_count + 5) / 6;

        // There can be fewer pages than before
        if (g_plugin_page >= pages) g_plugin_page = pages - 1;
        if (g_plugin_page < 0) g_plugin_page = 0;

        for (i = 0; i < 6; ++i)
        {
            integer plugin_index = g_plugin_page * 6 + i;
            if (plugin_index < plugin_count)
            {
                buttons = llListReplaceList(
                    buttons,
                    [llList2String(plugin_names, plugin_index)],
                    llList2Integer(button_places, i),
                    llList2Integer(button_places, i)
                );
            }
        }

        if (g_plugin_page > 0) buttons = llListReplaceList(buttons, ["◀"], 1, 1);
        if (g_plugin_page + 1 < pages) buttons = llListReplaceList(buttons, ["▶"], 2, 2);

        status = "▸ Loaded Plugins\n";
        status += "  ↳ " + (string)plugin_count + " detected";
    }

    string description = "\n" +
        "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ " + title + "\n\n" +
        status + "\n\n" +
        "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n" +
        footer;

    llDialog(id, description, buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_menu(string msg, key id)
{
    // Strict: an old dialog can still have the other buttons
    if (llListFindList(["Close", "Hide", "Show", "Update", "Animations"], [msg]) == -1 && is_strict(id))
    {
        open_dialog(id, FALSE);
        return;
    }

    if (msg == "Close")
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
        return;
    }

    if (msg == "Help")
    {
        if (g_is_plugins_page) give_help(id, PLUGINS_HELP_NOTECARD);
        else give_help(id, MAIN_HELP_NOTECARD);
        open_dialog(id, g_is_plugins_page);
        return;
    }

    if (msg == "Back")
    {
        request_access(id);
        return;
    }

    if (msg == "Plugins")
    {
        // Back from a plugin opens the page it was on
        if (!g_is_plugins_page) g_plugin_page = 0;

        // Plugins don't look at who uses them, so the locked wearer stops here. During a lockdown they
        // get Timer
        if (is_locked_wearer() &&
            llLinksetDataRead("$timer_now") != "" &&
            llGetInventoryType("*timer") == INVENTORY_SCRIPT)
        {
            llMessageLinked(LINK_THIS, (integer)llLinksetDataRead("plugin_timer_channel"), "", id);
        }
        else if (is_locked_wearer())
        {
            send_denied(id, "The collar is locked tight.");
            open_dialog(id, FALSE);
        }
        else
        {
            open_dialog(id, TRUE);
        }

        return;
    }

    if (g_is_plugins_page)
    {
        if (is_locked_wearer()) open_dialog(id, FALSE);
        else handle_plugin_menu(msg, id);
    }
    else
    {
        handle_main_menu(msg, id);
    }
}

handle_main_menu(string msg, key id)
{
    if (msg == "Access")
    {
        // Trust can't open Access. The captor gets Capture there
        if (g_menu_limits == LIMITS_TRUST)
        {
            if (llGetSubString(llLinksetDataRead("$captured"), 0, 35) == (string)id)
            {
                llMessageLinked(LINK_THIS, CAPTURE_LINK, "", id);
                return;
            }

            send_denied(id, "You don't have access to this collar.");
        }
        else
        {
            llMessageLinked(LINK_THIS, ACCESS_MENU, "", id);
            return;
        }
    }
    else if (msg == "Leash")
    {
        llMessageLinked(LINK_THIS, LEASH_MENU, "", id);
        return;
    }
    else if (msg == "RLV")
    {
        llMessageLinked(LINK_THIS, RLV_MENU, "", id);
        return;
    }
    else if (msg == "Animations")
    {
        llMessageLinked(LINK_THIS, ANIM_MENU, "", id);
        return;
    }
    else if (msg == "Settings")
    {
        llMessageLinked(LINK_THIS, SETTINGS_MENU, "", id);
        return;
    }
    else if (msg == "Hide" || msg == "Show")
    {
        // The wearer's Strict menu
        if (is_locked_wearer() && llLinksetDataRead("$set_allow_hide") == "0")
        {
            send_denied(id, "Allow Hide is off.");
        }
        else
        {
            llLinksetDataWrite("$hidden", (string)(msg == "Hide"));
            send_to_collar("hide|" + (string)(msg == "Hide"));
        }
    }
    else if (msg == "Weld")
    {
        // settings.lsl asks the wearer first
        if (llLinksetDataRead("$set_weldable") != "1")
        {
            send_denied(id, "Weldable is off.");
        }
        else if (get_rank(id) != 2)
        {
            send_denied(id, "Only an owner can weld the collar.");
        }
        else if (!is_collar_worn())
        {
            send_error(id, "Welding only works on the worn collar, not just the HUD.");
        }
        else if (llLinksetDataRead("$welded") != "1")
        {
            llMessageLinked(LINK_THIS, WELD_ASK, "", id);
            if (id == llGetOwner()) return;
        }
    }
    else if ((msg == "Lock" || msg == "Unlock") && llLinksetDataRead("$welded") == "1")
    {
        send_denied(id, "The collar is welded.");
    }
    else if (msg == "Unlock" && is_locked_wearer())
    {
        send_denied(id, "The collar is locked tight.");
    }
    else if (msg == "Lock" || msg == "Unlock")
    {
        // An old dialog can still say Lock while it's locked already
        integer should_lock = (msg == "Lock");
        if (should_lock != g_is_locked)
        {
            if (should_lock)
            {
                set_lock(TRUE, id);
                tell_wearer_lock(id);
                return;
            }

            // Unlocking needs the rank of who locked it, as long as someone of that rank is still on
            // the list
            string lock_rank = llLinksetDataRead("$rank:lock");
            string users = "," + llLinksetDataRead("$auth_users") + ",";
            if (is_owner_lockdown()) lock_rank = "2";
            if (lock_rank == "" ||
                id == llGetOwner() ||
                get_rank(id) >= (integer)lock_rank ||
                (llSubStringIndex(users, ",2,") == -1 &&
                    ((integer)lock_rank == 2 || llSubStringIndex(users, ",1,") == -1)))
            {
                set_lock(FALSE, id);
                tell_wearer_lock(id);
                return;
            }

            send_denied(id, "Someone with a higher rank set this.");
        }
    }
    else if (msg == "Redeliver" || msg == "Update")
    {
        if (id != llGetOwner())
        {
            send_denied(id, "Only the wearer can do that.");
            return;
        }

        if (g_experience_is_working)
        {
            send_message(id, "Checking for an update…");
            g_redelivery_query = llReadKeyValue(REDELIVERY_URL_KEY);
        }
        else
        {
            send_error(id, "The update server is offline. Try again later.");
        }

        return;
    }

    open_dialog(id, FALSE);
}

handle_plugin_menu(string msg, key id)
{
    if (msg == "◀" || msg == "▶")
    {
        if (msg == "▶") ++g_plugin_page;
        else --g_plugin_page;
        open_dialog(id, TRUE);
        return;
    }

    // Find the plugin with this name
    integer count = llGetInventoryNumber(INVENTORY_SCRIPT);
    integer i;
    for (i = 0; i < count; ++i)
    {
        string script = llGetInventoryName(INVENTORY_SCRIPT, i);
        if (llGetSubString(script, 0, 0) == "*")
        {
            string plugin_id = llGetSubString(script, 1, -1);
            string plugin_name = llLinksetDataRead("plugin_" + plugin_id);
            if (msg == plugin_name && plugin_name != "")
            {
                integer plugin_link = (integer)llLinksetDataRead("plugin_" + plugin_id + "_channel");

                llMessageLinked(LINK_THIS, plugin_link, "", id);
                return;
            }
        }
    }

    open_dialog(id, TRUE);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        // Comes first, everything below writes new data
        if (WIPE_ON_RESET && (llLinksetDataRead("$ho_restart") == "")) factory_reset();

        g_is_locked = (llLinksetDataRead("$lock_status") == "1");

        // Left over from older versions
        llLinksetDataDelete("$worn_status");
        llLinksetDataDelete("$item_version_url");
        llLinksetDataDelete("$set_sounds");
        llLinksetDataDelete("$item_brand");

        llLinksetDataWrite("$item_name", SYSTEM_NAME);
        llLinksetDataWrite("$item_version", SYSTEM_VERSION);
        check_version();

        // The collar answers with "hello", and gets everything
        llListen(COLLAR_CHANNEL, "", NULL_KEY, "");
        send_to_collar("sync");
        llSetTimerEvent(MEMORY_FIRST_CHECK);
    }

    attach(key id)
    {
        if (id)
        {
            send_to_collar("sync");
            llSetTimerEvent(MEMORY_FIRST_CHECK);
        }
    }

    timer()
    {
        // Every script sets its memory limit to what it uses. Once is enough while the HUD isn't worn
        llSetTimerEvent(MEMORY_CHECK_INTERVAL * (llGetAttached() != 0));
        string keep_free = llLinksetDataRead("$set_mem");
        if (keep_free != "") llMessageLinked(LINK_THIS, MEMORY_REPORT, keep_free, NULL_KEY);
    }

    dataserver(key query_id, string data)
    {
        if (query_id == g_version_query)
        {
            list result = llCSV2List(data);
            integer was_found = llList2Integer(result, 0);
            string server_data = llList2String(result, 1);

            if (was_found)
            {
                g_experience_is_working = TRUE;

                if (server_data != SYSTEM_VERSION)
                {
                    llLinksetDataWrite(
                        "$item_version", SYSTEM_VERSION + " " + "(" + server_data + " Available)"
                    );
                    g_menu_buttons = llListReplaceList(
                        g_menu_buttons, ["Update"], UPDATE_BUTTON, UPDATE_BUTTON
                    );
                }
                else
                {
                    llLinksetDataWrite("$item_version", SYSTEM_VERSION + " " + "(Current)");
                    g_menu_buttons = llListReplaceList(
                        g_menu_buttons, ["Redeliver"], UPDATE_BUTTON, UPDATE_BUTTON
                    );
                }
            }
            else
            {
                llLinksetDataWrite("$item_version", SYSTEM_VERSION + " " + "(Check failed)");
                g_experience_is_working = FALSE;
                g_menu_buttons = llListReplaceList(g_menu_buttons, ["--"], UPDATE_BUTTON, UPDATE_BUTTON);
            }
        }
        else if (query_id == g_website_query)
        {
            g_website = "";
            if (llGetSubString(data, 0, 1) == "1,") g_website = llDeleteSubString(data, 0, 1);

            // Not an address, or too long for the menu
            if ((llSubStringIndex(g_website, "http") != 0) || (llStringLength(g_website) > 100))
            {
                g_website = "";
            }
        }
        else if (query_id == g_redelivery_query)
        {
            list result = llCSV2List(data);
            integer was_found = llList2Integer(result, 0);
            string server_data = llList2String(result, 1);

            if (was_found && server_data != "")
            {
                string payload = "owner=" + (string)llGetOwner() + "&redeliver=" + PRODUCT_KEY;
                g_redelivery_request = llHTTPRequest(
                    server_data,
                    [HTTP_METHOD, "POST", HTTP_MIMETYPE, "application/x-www-form-urlencoded"],
                    payload
                );
            }
            else
            {
                send_error(llGetOwner(), "The update couldn't be sent. Try again later.");
            }
        }
    }

    http_response(key request_id, integer status, list metadata, string body)
    {
        // Every script gets every answer: only look at our own
        if (request_id != g_redelivery_request) return;
        g_redelivery_request = NULL_KEY;

        if (status != 200)
        {
            send_error(
                llGetOwner(), "The update couldn't be sent (" + (string)status + "). Try again later."
            );
        }
        else
        {
            send_message(
                llGetOwner(),
                "Aresia was sent to you. Keep everything you're offered, it can take a minute. Then right-click the new HUD " +
                    "in your inventory, choose Add (not Wear), and answer Yes on this HUD to keep your settings."
            );
        }
    }

    touch_end(integer total_number)
    {
        // The scripts are about to be reset by an update
        if (llLinksetDataRead("$ho_stopped") != "") return;
        key id = llDetectedKey(0);
        request_access(id);
    }

    on_rez(integer start_number)
    {
        check_version();
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_menu_channel)
        {
            handle_menu(msg, id);
        }
        else if (channel == COLLAR_CHANNEL)
        {
            // The old HUD is still worn and in charge
            if (llLinksetDataRead("$ho_beside") != "") return;
            integer is_question = (llGetSubString(msg, 0, 7) == "unweld?|");
            if (is_question || (llGetSubString(msg, 0, 6) == "unweld|"))
            {
                // The unwelder. "unweld?|<person>" asks if they may, "unweld|<person>" does it
                key person = (key)llGetSubString(msg, 7 + is_question, -1);
                string answer = "unweld_no";

                if (llList2Key(llGetObjectDetails(id, [OBJECT_CREATOR]), 0) != llGetCreator())
                {
                    return;
                }

                if (llLinksetDataRead("$welded") != "1")
                {
                    send_error(person, "The collar isn't welded.");
                }
                else if (get_rank(person) != 2)
                {
                    send_denied(person, "Only an owner can unweld the collar.");
                }
                else if (is_question)
                {
                    answer = "unweld_ok";
                }
                else
                {
                    llLinksetDataDelete("$welded");
                    play_sound(LOCK_SOUND, LOCK_VOLUME);
                    send_message(person, "Unwelded. The collar is still locked.");

                    if (person != llGetOwner())
                    {
                        send_message(
                            llGetOwner(),
                            "secondlife:///app/agent/" + (string)person +
                                "/about unwelded your collar. It's still locked."
                        );
                    }
                }

                if (is_question) llRegionSayTo(id, COLLAR_CHANNEL, answer);
            }
            else if (llGetOwnerKey(id) == llGetOwner())
            {
                // The worn collar
                list parts = llParseStringKeepNulls(msg, ["|"], []);
                string command = llList2String(parts, 0);
                if (command == "hello")
                {
                    // It gets the whole state
                    llLinksetDataWrite("$collar_key", (string)id);
                    llLinksetDataWrite("$collar_point", llList2String(parts, 1));
                    send_lock_status(is_rlv_active());
                    send_to_collar("hide|" + (string)(llLinksetDataRead("$hidden") == "1"));
                    llMessageLinked(LINK_THIS, COLLAR_SYNC, "", id);
                }
                else if (command == "touch")
                {
                    key toucher = (key)llList2String(parts, 1);

                    // The collar waits for an answer, or it tells them there's no HUD
                    llRegionSayTo(id, COLLAR_CHANNEL, "ack|" + (string)toucher);
                    request_access(toucher);
                }
                else if (command == "bye")
                {
                    llLinksetDataDelete("$collar_point");
                }
            }
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            if (str != "")
            {
                integer memory_limit = llGetUsedMemory() + (integer)str;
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
        else if (num == WELD_ACCEPTED)
        {
            // The wearer agreed. Check again, because that took a while
            if (!is_collar_worn())
            {
                send_error(id, "Welding only works on the worn collar, not just the HUD.");
            }
            else if (get_rank(id) == 2 &&
                llLinksetDataRead("$set_weldable") == "1" &&
                llLinksetDataRead("$welded") != "1")
            {
                llLinksetDataWrite("$welded", "1");
                set_lock(TRUE, id);
            }
        }
        else if (num == ACCESS_AUTH_CHECK_RESPONSE)
        {
            handle_access_answer(id, str);
        }
        else if (num == RLV_CHECKED)
        {
            // The collar only locks itself with RLV when there is RLV
            send_lock_status(is_rlv_active());
        }
        else if (num == RLV_TOGGLE)
        {
            if (str == "0") send_lock_status(FALSE);
        }
        else if (num == MAIN_DIALOG_MENU)
        {
            request_access(id);
        }
        else if (num == CAPTURE_ACTION &&
            (llGetSubString(str, 0, 3) == "lock" || llGetSubString(str, 0, 5) == "unlock"))
        {
            // Capture or Timer locks or unlocks, with the rank they give
            list parts = llParseString2List(str, [":"], []);
            string rank = llList2String(parts + ["1"], 1);
            integer should_lock = (llList2String(parts, 0) == "lock");

            // Nothing else unlocks an owner's Timer lockdown
            if (should_lock != g_is_locked &&
                llLinksetDataRead("$welded") != "1" &&
                (should_lock ||
                    (llLinksetDataRead("$rank:lock") == rank && (rank == "2" || !is_owner_lockdown()))))
            {
                g_no_menu = TRUE;
                set_lock(should_lock, id);
                g_no_menu = FALSE;
                if (should_lock) llLinksetDataWrite("$rank:lock", rank);
            }
        }
        else if (num == CHAT_COMMAND)
        {
            string command = llToLower(str);
            if (command == "menu" || command == "plugins")
            {
                // The same as a touch
                request_access(id);
                g_open_plugins_page = (command == "plugins");
            }
            else if (command == "help")
            {
                give_help(id, MAIN_HELP_NOTECARD);
            }
            else if (llListFindList(["lock", "unlock", "weld", "update"], [command]) != -1)
            {
                // The button's own code, for who said it instead of who has the menu open
                integer old_limits = g_menu_limits;
                integer was_locked = g_is_locked;
                string users = "," + llLinksetDataRead("$auth_users") + ",";

                g_menu_limits = (id == llGetOwner() &&
                    llSubStringIndex(users, "," + (string)id + ",2,") == -1 &&
                    (llSubStringIndex(users, ",2,") != -1 ||
                        (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
                        llLinksetDataRead("$captured") != ""));
                g_no_menu = TRUE;
                handle_main_menu(
                    llToUpper(llGetSubString(command, 0, 0)) + llDeleteSubString(command, 0, 0), id
                );
                g_no_menu = FALSE;
                g_menu_limits = old_limits;

                if (g_is_locked != was_locked)
                {
                    send_message(
                        id, llList2String(["The collar is unlocked.", "The collar is locked."], g_is_locked)
                    );
                }
                else if ((command == "lock") && was_locked && (llLinksetDataRead("$welded") != "1"))
                {
                    // Nothing changed
                    send_message(id, "The collar is already locked.");
                }
                else if ((command == "unlock") && (!was_locked))
                {
                    send_message(id, "The collar is already unlocked.");
                }
            }
        }
    }

    changed(integer change)
    {
        string captured = llLinksetDataRead("$captured");
        if ((change & CHANGED_INVENTORY) &&
            (captured != "") &&
            (llGetInventoryType(CAPTURE_SCRIPT) != INVENTORY_SCRIPT))
        {
            // The capture script is gone, so nothing could end the capture any more
            llLinksetDataDelete("$captured");
            llMessageLinked(LINK_THIS, CAPTURE_ACTION, "trust-", (key)llGetSubString(captured, 0, 35));

            if (llList2String(llParseStringKeepNulls(captured, ["|"], []), 5) == "1")
            {
                llMessageLinked(LINK_THIS, CAPTURE_ACTION, "block-", llGetOwner());
            }
        }

        if (change & CHANGED_OWNER)
        {
            // A new wearer starts unlocked
            llLinksetDataDelete("$lock_status");
            llLinksetDataDelete("$welded");
            llLinksetDataDelete("rlv_req:dialogs");
            llLinksetDataDeleteFound("^\\$rank:", "");
            llResetScript();
        }
    }
}
