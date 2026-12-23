// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  wardrobe.lsl   (in-world name: "*wardrobe")
//
//  Dresses and undresses the wearer from their #RLV/Aresia folder.
//  Needs RLV.
//
//    Outfits  one folder per outfit, sorted in folders if you like. Putting
//             one on takes everything else off first, except Body, the
//             collar, HUDs and what's locked.
//    Gear     things to wear with any outfit.
//    Body     what always stays on: body, head, hair, skin. Each folder in
//             it is a body, and only one is worn at a time.
//
//    Strip    takes off one worn thing. Strip All takes off everything.
//    Lock     what's worn from a folder can't be taken off. Only the same
//             rank or higher can unlock it.
//
//  Chat: wardrobe strip | outfit <name> | wear <gear folder> | remove <gear folder>
//
//  Saved in linkset data:
//    $wardrobe_locks   folder|rank|who locked it|...
//    $wardrobe_outfit  the last outfit put on
//    rlv_req:wardrobe  the RLV commands of the locks
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME     = "Wardrobe";                   // the button on the Plugins page
integer WARDROBE_LINK   = 8400;                         // this plugin's link number
string  ROOT_FOLDER     = "Aresia";                     // the wardrobe's folder in #RLV
list    SECTION_FOLDERS = ["Outfits", "Gear", "Body"];  // its folders, in this order: outfits, gear, what stays on
float   RLV_TIMEOUT     = 10.0;                         // seconds to wait for an answer from RLV
float   STRIP_WAIT      = 3.0;                          // seconds between taking everything off and putting the outfit on
float   REFRESH_WAIT    = 2.0;                          // seconds after a change before the menu shows what's worn
integer MAX_LOCKS       = 20;
integer MAX_NAME_LENGTH = 16;                           // longer names don't fit in a dialog
integer MAX_PATH_LENGTH = 24;                           // longer folder paths are cut at the front
string  HELP_NOTECARD   = "~Wardrobe_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "commands|"
integer CHAT_COMMAND              = 7000;      // "plugins" opens the Plugins page
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RLV ANSWERS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The order @getoutfit answers in. 9 to 12 are body parts, which can't come off
list LAYERS = [
    "gloves", "jacket", "pants", "shirt", "shoes", "skirt", "socks", "underpants", "undershirt",
    "skin", "eyes", "hair", "shape", "alpha", "tattoo", "physics", "universal"
];

// @getinvworn answers with these numbers, 0 to 3
list WORN_NAMES = ["empty", "not worn", "some worn", "all worn"];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER    = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
list   RANK_NAMES = ["Public", "Wearer", "Trust", "Owner"];  // rank + 1

// Their place in SECTION_FOLDERS
integer SECTION_OUTFITS = 0;
integer SECTION_GEAR    = 1;
integer SECTION_BODY    = 2;

integer VIEW_MAIN    = 0;
integer VIEW_FOLDERS = 1;  // the folders in a folder
integer VIEW_OPTIONS = 2;  // what you can do with a folder
integer VIEW_STRIP   = 3;
integer VIEW_LOCKS   = 4;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;
integer g_menu_listener;
key     g_menu_user;
integer g_menu_view;
integer g_first_shown;        // the first item shown of a list
integer g_options_from_list;  // Back goes to the folder's list
string  g_path;               // the folder shown, like "Gear/Bondage"
string  g_path_worn;          // how much of it is worn, two numbers (see WORN_NAMES)
list    g_folders;            // the folders in it: [name, worn numbers, ...]
list    g_worn_items;         // Strip: attachments (keys) and layers
list    g_locks;              // [folder, rank, who, ...]
string  g_taking_off;         // Strip: what was just taken off, to see if it worked

// Asking RLV something
integer g_rlv_channel;
integer g_rlv_listener;
string  g_rlv_question;   // "list", "strip", "outfit", "body", "swap", "lock", "wear" or "remove"
string  g_wanted_folder;  // "*" = Strip All

// Changing outfits
string  g_changing_to;  // the outfit, "*" = Strip All, "" = not changing
key     g_changed_by;
integer g_reopen_menu;  // show the menu again when it's done

// When to do something (llGetTime), 0.0 = nothing to do
float g_rlv_timeout_time;
float g_dress_time;
float g_refresh_time;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer is_rlv_active()
{
    return ((llLinksetDataRead("$rlv_enabled") != "0") && (llLinksetDataRead("$rlv_detected") == "1"));
}

// An attachment (key) or a layer.
string get_item_name(string item)
{
    if (llStringLength(item) == 36)
    {
        return llList2String(llGetObjectDetails((key)item, [OBJECT_NAME]), 0);
    }

    return llToUpper(llGetSubString(item, 0, 0)) + llDeleteSubString(item, 0, 0) + " (layer)";
}

// A max_length below zero keeps the end of the text instead of the start.
string shorten_text(string text, integer max_length)
{
    if (max_length < 0)
    {
        if (llStringLength(text) <= -max_length) return text;
        return "…" + llGetSubString(text, max_length + 1, -1);
    }

    if (llStringLength(text) <= max_length) return text;

    return llGetSubString(text, 0, max_length - 2) + "…";
}

// Cuts the text to what fits in a dialog.
string fit_dialog_text(string text)
{
    string encoded = llStringToBase64(text);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > 508)
    {
        text = llDeleteSubString(text, -2, -1);
        encoded = llStringToBase64(text);
    }

    return text;
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// RLV answers on a new channel each time.
ask_rlv(string question, string rlv_command)
{
    llListenRemove(g_rlv_listener);
    g_rlv_channel = 1 + (integer)llFrand(2000000000.0);
    g_rlv_listener = llListen(g_rlv_channel, "", llGetOwner(), "");
    g_rlv_question = question;
    g_rlv_timeout_time = llGetTime() + RLV_TIMEOUT;
    llSetTimerEvent(0.5);
    llOwnerSay("@" + rlv_command + "=" + (string)g_rlv_channel);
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

    return -(id != llGetOwner());
}

integer has_access(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    string id_entry = "," + (string)id + ",";

    if (id == llGetOwner())
    {
        // Block Wearer keeps the wearer out while there is an owner or a captor
        if ((llSubStringIndex(users, id_entry + "0,") != -1) &&
            ((llSubStringIndex(users, ",2,") != -1) || (llLinksetDataRead("$captured") != "")))
        {
            return FALSE;
        }

        if ((llLinksetDataRead("$lock_status") != "1") || (llSubStringIndex(users, id_entry + "2,") != -1))
        {
            return TRUE;
        }

        return !(
            (llSubStringIndex(users, ",2,") != -1) ||
                ((llLinksetDataRead("$auth_public") == "1") && (llLinksetDataRead("$rank:lock") != "")) ||
                (llLinksetDataRead("$captured") != "")
        );
    }

    if ((llSubStringIndex(users, id_entry + "2,") != -1) || (llSubStringIndex(users, id_entry + "1,") != -1))
    {
        return TRUE;
    }

    if (llSubStringIndex(users, id_entry + "0,") != -1) return FALSE;

    return ((llLinksetDataRead("$auth_public") == "1") ||
        ((llLinksetDataRead("$auth_friends") == "1") && llIsFriend(id)) ||
        ((llLinksetDataRead("$auth_group") == "1") && llSameGroup(id)));
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LOCKS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// TRUE when the lock was set by a higher rank than id's. The lock of someone who lost that rank doesn't
// count.
integer is_lock_held(integer lock_index, key id)
{
    integer lock_rank = (integer)llList2String(g_locks, lock_index + 1);
    return ((get_rank(id) < lock_rank) &&
        (get_rank((key)llList2String(g_locks, lock_index + 2)) >= lock_rank));
}

// The lock on this folder, or -1.
integer find_lock(string path)
{
    return llListFindList(g_locks, [path]);
}

// The lock on this folder or on one above it, or -1.
integer find_covering_lock(string path)
{
    integer lock_index;
    for (lock_index = 0; lock_index < llGetListLength(g_locks); lock_index += 3)
    {
        if (llSubStringIndex(path + "/", llList2String(g_locks, lock_index) + "/") == 0)
        {
            return lock_index;
        }
    }

    return -1;
}

// Saves the locks and sends them to RLV. extra is locked too, while an outfit changes.
update_locks(string extra)
{
    llLinksetDataWrite("$wardrobe_locks", llDumpList2String(g_locks, "|"));
    integer lock_index;
    for (lock_index = 0; lock_index < llGetListLength(g_locks); lock_index += 3)
    {
        if (extra != "") extra += ",";
        extra += "detachallthis:" + ROOT_FOLDER + "/" + llList2String(g_locks, lock_index);
    }

    if (extra == "") llLinksetDataDelete("rlv_req:wardrobe");
    else llLinksetDataWrite("rlv_req:wardrobe", extra);
    llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WARDROBE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Used by the buttons and the chat commands. FALSE when nothing was done.
integer change_wardrobe(key id, string action, string path)
{
    integer lock_index = find_lock(path);
    if (action == "unlock")
    {
        if (lock_index == -1) return FALSE;

        if (is_lock_held(lock_index, id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
            return FALSE;
        }

        g_locks = llDeleteSubList(g_locks, lock_index, lock_index + 2);
        update_locks("");
        return TRUE;
    }

    if (action == "lock")
    {
        // Only what is worn can be locked
        if (lock_index != -1) return FALSE;
        integer worn = (integer)g_path_worn;
        if ((worn / 10 < 2) && (worn % 10 < 2))
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Put it on first: only what's worn can be locked.", id);
        }
        else if (llGetListLength(g_locks) >= 3 * MAX_LOCKS)
        {
            llMessageLinked(
                LINK_THIS, SAY_ERROR, "That's " + (string)MAX_LOCKS + " locks already. Unlock one first.", id
            );
        }
        else
        {
            g_locks += [path, (string)get_rank(id), (string)id];
            update_locks("");
            return TRUE;
        }

        return FALSE;
    }

    if (!is_rlv_active())
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, "Wardrobe needs RLV.", id);
    }
    else if (g_changing_to != "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, "The wardrobe is changing clothes. Try again in a moment.", id);
    }
    else if ((action == "remove") && (find_covering_lock(path) != -1))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "That's locked.", id);
    }
    else if ((action == "wear") || (action == "replace"))
    {
        // "over" adds it. "replace" takes off what is on the same spots, as Wear does in the viewer
        string attach_mode = "over";
        list folders = llParseString2List(path, ["/"], []);
        if (action == "replace") attach_mode = "";
        if ((action == "replace") &&
            (llGetListLength(folders) == SECTION_BODY) &&
            (llList2String(folders, 0) == llList2String(SECTION_FOLDERS, SECTION_BODY)))
        {
            g_wanted_folder = path;
            g_changed_by = id;
            ask_rlv("swap", "getinvworn:" + ROOT_FOLDER + "/" + llList2String(SECTION_FOLDERS, SECTION_BODY));
        }
        else if (path == llList2String(SECTION_FOLDERS, SECTION_BODY))
        {
            llOwnerSay("@attach" + attach_mode + ":" + ROOT_FOLDER + "/" + path + "=force");
        }
        else
        {
            llOwnerSay("@attachall" + attach_mode + ":" + ROOT_FOLDER + "/" + path + "=force");
        }

        return TRUE;
    }
    else if (action == "remove")
    {
        llOwnerSay("@detachall:" + ROOT_FOLDER + "/" + path + "=force");
        return TRUE;
    }
    else
    {
        // No other outfit can be put on while one is locked
        if (path != "*")
        {
            integer index;
            for (index = 0; index < llGetListLength(g_locks); index += 3)
            {
                string locked_folder = llList2String(g_locks, index);
                if ((llSubStringIndex(
                    locked_folder + "/", llList2String(SECTION_FOLDERS, SECTION_OUTFITS) + "/"
                ) == 0) && (llSubStringIndex(path + "/", locked_folder + "/") != 0))
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, locked_folder + " is locked.", id);
                    return FALSE;
                }
            }
        }

        // First see if the outfit exists, then if there is a Body folder
        g_wanted_folder = path;
        g_changed_by = id;

        if (path == "*")
        {
            ask_rlv("body", "getinvworn:" + ROOT_FOLDER + "/" + llList2String(SECTION_FOLDERS, SECTION_BODY));
        }
        else
        {
            ask_rlv("outfit", "getinvworn:" + ROOT_FOLDER + "/" + path);
        }

        return TRUE;
    }

    return FALSE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    g_menu_user = id;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string list_name;
    string list_rows;
    string footer;
    string extra_button = "--";
    list buttons;
    list number_buttons;
    integer total = -1;
    integer i;
    integer section = llListFindList(
        SECTION_FOLDERS, [llList2String(llParseString2List(g_path, ["/"], []), 0)]
    );

    if (g_menu_view == VIEW_MAIN)
    {
        string outfit = llLinksetDataRead("$wardrobe_outfit");
        if (outfit == "")
        {
            outfit = "None";
        }
        else
        {
            outfit = llDeleteSubString(
                outfit, 0, llStringLength(llList2String(SECTION_FOLDERS, SECTION_OUTFITS))
            );
        }

        description += "Wardrobe\n\n▸ Status\n  ↳ Outfit → " + shorten_text(outfit, -MAX_PATH_LENGTH) +
            "\n  ↳ Locks → " + (string)(llGetListLength(g_locks) / 3) +
            "\n  ↳ RLV → " + llList2String(["Off", "On"], is_rlv_active()) +
            "\n\n▸ Folders → #RLV/" + ROOT_FOLDER + "\n  ↳ " + llDumpList2String(SECTION_FOLDERS, " · ");
        footer = "Outfits change everything. Gear goes on and off with any outfit. Body stays on through outfit changes.";
        buttons = [
            "Back", "--", "Help",
            "--", "--", "--",
            "Strip", "Locks", "Strip All",
            "Body", "Outfits", "Gear"
        ];
    }
    else if (g_menu_view == VIEW_FOLDERS)
    {
        // The folders in this folder
        total = llGetListLength(g_folders) / 2;
        list_name = shorten_text(g_path, 4 - MAX_PATH_LENGTH);

        for (i = g_first_shown; (i < g_first_shown + 6) && (i < total); ++i)
        {
            string folder_name = llList2String(g_folders, 2 * i);
            integer worn = (integer)llList2String(g_folders, 2 * i + 1);
            integer lock_index = find_lock(g_path + "/" + folder_name);

            list_rows += "\n  ↳ " + (string)(i - g_first_shown + 1) + " → " +
                llList2String(["", "● "], (worn / 10 > 1) || (worn % 10 > 1)) +
                shorten_text(folder_name, MAX_NAME_LENGTH);
            if (lock_index != -1) list_rows += " 🔒";
            number_buttons += [(string)(i - g_first_shown + 1)];
        }

        if (!total) list_rows = "\n  ↳ No folders here.";
        footer = "● worn · 🔒 locked";
        if ((g_path_worn != "00") && (section > 0)) extra_button = "Options";
    }
    else if (g_menu_view == VIEW_OPTIONS)
    {
        // What you can do with this folder
        integer items_worn = (integer)g_path_worn / 10;
        integer inside_worn = (integer)g_path_worn % 10;
        integer lock_index = find_lock(g_path);
        string lock_text = "None";
        string lock_button = "--";

        if (lock_index != -1)
        {
            lock_text = "Locked · " +
                llList2String(RANK_NAMES, (integer)llList2String(g_locks, lock_index + 1) + 1);
            lock_button = "Unlock";
        }
        else
        {
            lock_index = find_covering_lock(g_path);
            if (lock_index != -1)
            {
                lock_text = "from " + shorten_text(llList2String(g_locks, lock_index), -MAX_PATH_LENGTH);
            }
            else if ((items_worn > 1) || (inside_worn > 1))
            {
                lock_button = "Lock";
            }
        }

        description += "Wardrobe → " + shorten_text(g_path, -MAX_PATH_LENGTH) +
            "\n\n▸ This Folder\n  ↳ Items → " + llList2String(WORN_NAMES, items_worn);
        if (inside_worn) description += "\n  ↳ Inside → " + llList2String(WORN_NAMES, inside_worn);
        description += "\n  ↳ Lock → " + lock_text;
        buttons = [
            "Back", "--", "Help",
            lock_button, "--", "--",
            "Wear", "Remove", "--",
            "--", "--", "--"
        ];
        footer = "Wear and Remove take its folders too. Lock: what's worn from it can't be taken off.";

        if (section != SECTION_GEAR)
        {
            buttons = [
                "Back", "--", "Help",
                lock_button, "--", "--",
                "Wear", "Add", "Remove",
                "--", "--", "--"
            ];
            footer = "Wear: everything else comes off first, but Body, the collar and what's locked. Add: put it on over the rest.";

            if (section == SECTION_BODY)
            {
                integer depth = llGetListLength(llParseString2List(g_path, ["/"], []));
                footer = "Wear: what's on the same spots comes off. Add: put it on over the rest. Both take its folders.";

                if (depth == 1)
                {
                    footer = "Wear and Add: only what's right in Body. Each folder in it is a body: open one to wear it.";
                }

                if (depth == 2)
                {
                    footer = "Each folder in Body is a body. Wear: the other bodies come off, then this one goes on. Add: put it on over the rest.";
                }
            }
        }
    }
    else if (g_menu_view == VIEW_STRIP)
    {
        total = llGetListLength(g_worn_items);
        list_name = "Strip";

        for (i = g_first_shown; (i < g_first_shown + 6) && (i < total); ++i)
        {
            list_rows += "\n  ↳ " + (string)(i - g_first_shown + 1) + " → " +
                shorten_text(get_item_name(llList2String(g_worn_items, i)), MAX_NAME_LENGTH + 8);
            number_buttons += [(string)(i - g_first_shown + 1)];
        }

        if (!total) list_rows = "\n  ↳ Nothing to take off.";
        footer = "Choose a number to take it off. What's locked stays on.";
    }
    else
    {
        total = llGetListLength(g_locks) / 3;
        list_name = "Locks";

        for (i = g_first_shown; (i < g_first_shown + 6) && (i < total); ++i)
        {
            list_rows += "\n  ↳ " + (string)(i - g_first_shown + 1) + " → " +
                shorten_text(llList2String(g_locks, 3 * i), -MAX_PATH_LENGTH);
            number_buttons += [(string)(i - g_first_shown + 1)];
        }

        if (!total) list_rows = "\n  ↳ No locks.";
        footer = "Choose a number to unlock it.";
    }

    if (total != -1)
    {
        // The lists all have the same layout: the numbers in the middle, the arrows below
        integer pages = (total + 5) / 6;
        if (pages < 1) pages = 1;
        description += list_name + " · " + (string)(g_first_shown / 6 + 1) + " / " + (string)pages + "\n" +
            list_rows;

        while (llGetListLength(number_buttons) < 6)
        {
            number_buttons += ["--"];
        }

        string previous_button = "--";
        string next_button = "--";
        if (g_first_shown > 0) previous_button = "◀";
        if (g_first_shown + 6 < total) next_button = "▶";
        buttons = ["Back", previous_button, next_button] + llList2List(number_buttons, 3, 5) +
            llList2List(number_buttons, 0, 2) + [extra_button, "--", "Help"];
    }

    llDialog(id, fit_dialog_text(description + "\n\n" + DIVIDER + "\n" + footer), buttons, g_menu_channel);
}

handle_button(key id, string msg)
{
    integer number = (integer)msg;
    integer section = llListFindList(
        SECTION_FOLDERS, [llList2String(llParseString2List(g_path, ["/"], []), 0)]
    );

    if (msg == "Help")
    {
        if (llGetInventoryType(HELP_NOTECARD) == INVENTORY_NOTECARD)
        {
            llGiveInventory(id, HELP_NOTECARD);
        }
        else
        {
            llMessageLinked(
                LINK_THIS, SAY_ERROR, "The " + HELP_NOTECARD + " notecard is missing from the HUD.", id
            );
        }
    }
    else if (msg == "Back")
    {
        if (g_menu_view == VIEW_MAIN)
        {
            llListenRemove(g_menu_listener);
            llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
            return;
        }

        // Back from the options to the folder's list
        if ((g_menu_view == VIEW_OPTIONS) && g_options_from_list)
        {
            g_menu_view = VIEW_FOLDERS;
        }
        else if (g_menu_view < VIEW_STRIP)
        {
            // One folder up
            list folders = llParseString2List(g_path, ["/"], []);
            g_first_shown = 0;
            g_menu_view = VIEW_MAIN;

            if (llGetListLength(folders) > 1)
            {
                g_path = llDumpList2String(llDeleteSubList(folders, -1, -1), "/");
                g_menu_view = VIEW_FOLDERS;
                g_menu_user = id;
                ask_rlv("list", "getinvworn:" + ROOT_FOLDER + "/" + g_path);
                return;
            }
        }
        else
        {
            g_menu_view = VIEW_MAIN;
        }
    }
    else if (msg == "◀")
    {
        if (g_first_shown >= 6) g_first_shown -= 6;
    }
    else if (msg == "▶")
    {
        g_first_shown += 6;
    }
    else if (llListFindList(SECTION_FOLDERS + ["Strip"], [msg]) != -1)
    {
        // RLV is asked first what's worn
        if (!is_rlv_active())
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Wardrobe needs RLV.", id);
        }
        else
        {
            g_first_shown = 0;
            g_menu_user = id;

            if (msg == "Strip")
            {
                g_menu_view = VIEW_STRIP;
                ask_rlv("strip", "getoutfit");
            }
            else
            {
                g_path = msg;
                g_menu_view = VIEW_FOLDERS;
                ask_rlv("list", "getinvworn:" + ROOT_FOLDER + "/" + msg);
            }

            return;
        }
    }
    else if (msg == "Locks")
    {
        g_menu_view = VIEW_LOCKS;
        g_first_shown = 0;
    }
    else if (msg == "Options")
    {
        g_menu_view = VIEW_OPTIONS;
        g_options_from_list = TRUE;
    }
    else if (msg == "Strip All")
    {
        g_reopen_menu = TRUE;
        if (change_wardrobe(id, "outfit", "*")) return;
    }
    else if ((msg == "Wear") || (msg == "Add") || (msg == "Remove"))
    {
        // In Outfits, Wear changes the outfit. In Body, it takes off what is on the same spots
        string action = llList2String(["wear", "remove"], msg == "Remove");
        if (msg == "Wear")
        {
            if (!section) action = "outfit";
            else if (section == SECTION_BODY) action = "replace";
        }

        g_reopen_menu = TRUE;

        if (change_wardrobe(id, action, g_path))
        {
            if ((action != "outfit") && (g_rlv_question != "swap"))
            {
                g_refresh_time = llGetTime() + REFRESH_WAIT;
                llSetTimerEvent(0.5);
            }

            return;
        }
    }
    else if (msg == "Lock")
    {
        // Ask again what is worn: a change may not be done yet
        if ((g_rlv_question != "") || (g_changing_to != ""))
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "The wardrobe is busy. Try again in a moment.", id);
        }
        else if (!is_rlv_active())
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Wardrobe needs RLV.", id);
        }
        else
        {
            g_changed_by = id;
            g_wanted_folder = g_path;
            ask_rlv("lock", "getinvworn:" + ROOT_FOLDER + "/" + g_path);
            return;
        }
    }
    else if (msg == "Unlock")
    {
        change_wardrobe(id, "unlock", g_path);
    }
    else if ((number >= 1) && (number <= 6))
    {
        integer item_index = g_first_shown + number - 1;
        if ((g_menu_view == VIEW_FOLDERS) && (item_index < llGetListLength(g_folders) / 2))
        {
            // Open that folder
            g_path += "/" + llList2String(g_folders, 2 * item_index);
            g_first_shown = 0;
            g_options_from_list = FALSE;
            g_menu_user = id;
            ask_rlv("list", "getinvworn:" + ROOT_FOLDER + "/" + g_path);
            return;
        }

        if ((g_menu_view == VIEW_STRIP) && (item_index < llGetListLength(g_worn_items)))
        {
            // Take it off, then look again if it worked
            g_taking_off = llList2String(g_worn_items, item_index);
            if (llStringLength(g_taking_off) == 36) llOwnerSay("@remattach:" + g_taking_off + "=force");
            else llOwnerSay("@remoutfit:" + g_taking_off + "=force");
            g_refresh_time = llGetTime() + REFRESH_WAIT;
            llSetTimerEvent(0.5);
            return;
        }

        if ((g_menu_view == VIEW_LOCKS) && (item_index < llGetListLength(g_locks) / 3))
        {
            change_wardrobe(id, "unlock", llList2String(g_locks, 3 * item_index));

            if ((g_first_shown >= llGetListLength(g_locks) / 3) && (g_first_shown >= 6))
            {
                g_first_shown -= 6;
            }
        }
    }

    open_dialog(id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        // The Plugins page and the chat commands find a plugin by these
        string plugin_id = llDeleteSubString(llGetScriptName(), 0, 0);
        llLinksetDataWrite("plugin_" + plugin_id, PLUGIN_NAME);
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)WARDROBE_LINK);

        // A restart during an outfit change would leave the Body lock on
        string saved = llLinksetDataRead("$wardrobe_locks");
        if (saved != "") g_locks = llParseStringKeepNulls(saved, ["|"], []);
        update_locks("");
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without locks
            llLinksetDataDeleteFound("^\\$wardrobe", "");
            llLinksetDataDelete("rlv_req:wardrobe");
            llResetScript();
        }
    }

    timer()
    {
        float now = llGetTime();

        // RLV didn't answer
        if ((g_rlv_timeout_time != 0.0) && (now >= g_rlv_timeout_time))
        {
            key asker = g_changed_by;
            if ((g_rlv_question == "list") || (g_rlv_question == "strip")) asker = g_menu_user;
            g_rlv_timeout_time = 0.0;
            g_rlv_question = "";
            g_reopen_menu = FALSE;
            llListenRemove(g_rlv_listener);
            llMessageLinked(LINK_THIS, SAY_ERROR, "RLV didn't answer.", asker);
        }

        if ((g_dress_time != 0.0) && (now >= g_dress_time))
        {
            // Everything is off: put the outfit on
            string msg = "Took everything off.";
            string wearer_msg = " took everything off you.";
            g_dress_time = 0.0;
            update_locks("");

            if (g_changing_to == "*")
            {
                // The outfit still counts as worn while a lock keeps a part of it on
                string outfit = llLinksetDataRead("$wardrobe_outfit") + "/";
                integer kept = FALSE;
                integer index;

                for (index = 0; index < llGetListLength(g_locks); index += 3)
                {
                    string locked_folder = llList2String(g_locks, index) + "/";
                    if ((llSubStringIndex(outfit, locked_folder) == 0) ||
                        (llSubStringIndex(locked_folder, outfit) == 0))
                    {
                        kept = TRUE;
                    }
                }

                if (!kept) llLinksetDataDelete("$wardrobe_outfit");
            }
            else
            {
                llOwnerSay("@attachallover:" + ROOT_FOLDER + "/" + g_changing_to + "=force");
                llLinksetDataWrite("$wardrobe_outfit", g_changing_to);
                string outfit_name = llDeleteSubString(
                    g_changing_to, 0, llStringLength(llList2String(SECTION_FOLDERS, SECTION_OUTFITS))
                );
                msg = "Put on " + outfit_name + ".";
                wearer_msg = " put " + outfit_name + " on you.";
            }

            send_message(g_changed_by, msg);

            if (g_changed_by != llGetOwner())
            {
                send_message(
                    llGetOwner(), "secondlife:///app/agent/" + (string)g_changed_by + "/about" + wearer_msg
                );
            }

            g_changing_to = "";
            if (g_reopen_menu) g_refresh_time = now + REFRESH_WAIT;
            g_reopen_menu = FALSE;
        }

        // Show the menu again
        if ((g_refresh_time != 0.0) && (now >= g_refresh_time))
        {
            g_refresh_time = 0.0;

            if ((g_menu_view == VIEW_FOLDERS) || (g_menu_view == VIEW_OPTIONS))
            {
                ask_rlv("list", "getinvworn:" + ROOT_FOLDER + "/" + g_path);
            }
            else if (g_menu_view == VIEW_STRIP)
            {
                ask_rlv("strip", "getoutfit");
            }
            else
            {
                open_dialog(g_menu_user);
            }
        }

        if ((g_rlv_timeout_time == 0.0) && (g_dress_time == 0.0) && (g_refresh_time == 0.0))
        {
            llSetTimerEvent(0.0);
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_rlv_channel)
        {
            // An answer from RLV
            list parts;
            string rlv_command;
            integer i;
            string question = g_rlv_question;

            llListenRemove(g_rlv_listener);
            g_rlv_timeout_time = 0.0;
            g_rlv_question = "";

            if (question == "outfit")
            {
                // The outfit has to exist and have items of its own
                string error_text = "";
                if (msg == "")
                {
                    error_text = "There's no #RLV/" + ROOT_FOLDER + "/" + g_wanted_folder + " folder.";
                }
                else if (llGetSubString(msg, 1, 1) == "0")
                {
                    error_text = g_wanted_folder + " isn't an outfit: it has no items of its own.";
                }

                if (error_text == "")
                {
                    ask_rlv(
                        "body",
                        "getinvworn:" + ROOT_FOLDER + "/" + llList2String(SECTION_FOLDERS, SECTION_BODY)
                    );
                }
                else
                {
                    llMessageLinked(LINK_THIS, SAY_ERROR, error_text, g_changed_by);
                    if (g_reopen_menu) open_dialog(g_menu_user);
                    g_reopen_menu = FALSE;
                }
            }
            else if (question == "lock")
            {
                // Lock what is worn of the folder right now
                if (msg == "")
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        "There's no #RLV/" + ROOT_FOLDER + "/" + g_wanted_folder + " folder.",
                        g_changed_by
                    );
                }
                else
                {
                    g_path_worn = llGetSubString(
                        llList2String(llParseStringKeepNulls(msg, [","], []), 0), -2, -1
                    );
                    change_wardrobe(g_changed_by, "lock", g_wanted_folder);
                }

                open_dialog(g_menu_user);
            }
            else if ((question == "wear") || (question == "remove"))
            {
                // The gear folder from a chat command exists
                if (msg == "")
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        "There's no #RLV/" + ROOT_FOLDER + "/" + g_wanted_folder + " folder.",
                        g_changed_by
                    );
                }
                else if (change_wardrobe(g_changed_by, question, g_wanted_folder))
                {
                    send_message(
                        g_changed_by,
                        "Wardrobe → " + question + " " +
                            llDeleteSubString(
                                g_wanted_folder,
                                0,
                                llStringLength(llList2String(SECTION_FOLDERS, SECTION_GEAR))
                            )
                    );
                }
            }
            else if (question == "body")
            {
                if (msg == "")
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        "There's no #RLV/" + ROOT_FOLDER + "/" +
                            llList2String(SECTION_FOLDERS, SECTION_BODY) +
                            " folder. Make it first, with what must stay on (body, head, hair): an outfit change takes everything else off.",
                        g_changed_by
                    );
                    if (g_reopen_menu) open_dialog(g_menu_user);
                    g_reopen_menu = FALSE;
                    return;
                }

                // Lock Body, then take everything off. The outfit follows after STRIP_WAIT
                g_changing_to = g_wanted_folder;
                update_locks(
                    "detachallthis:" + ROOT_FOLDER + "/" + llList2String(SECTION_FOLDERS, SECTION_BODY)
                );
                list attachments = llGetAttachedList(llGetOwner());
                rlv_command = "remoutfit=force";

                for (i = 0; i < llGetListLength(attachments); ++i)
                {
                    if (llList2String(attachments, i) != llLinksetDataRead("$collar_key"))
                    {
                        if (llStringLength(rlv_command) > 800)
                        {
                            llMessageLinked(LINK_THIS, RLV_FORCE, rlv_command + "|", NULL_KEY);
                            rlv_command = "";
                        }

                        if (rlv_command != "") rlv_command += ",";
                        rlv_command += "remattach:" + llList2String(attachments, i) + "=force";
                    }
                }

                llMessageLinked(LINK_THIS, RLV_FORCE, rlv_command + "|", NULL_KEY);
                g_dress_time = llGetTime() + STRIP_WAIT;
                llSetTimerEvent(0.5);
            }
            else if (question == "swap")
            {
                // Change bodies: take the other ones off, put this one on
                parts = llParseStringKeepNulls(msg, [","], []);
                rlv_command = "@";

                for (i = 1; i < llGetListLength(parts); ++i)
                {
                    string folder = llList2String(parts, i);
                    integer bar = llSubStringIndex(folder, "|");
                    integer worn = (integer)llGetSubString(folder, bar + 1, -1);

                    folder = llList2String(SECTION_FOLDERS, SECTION_BODY) + "/" +
                        llGetSubString(folder, 0, bar - 1);
                    if ((bar > 0) && (folder != g_wanted_folder) && ((worn / 10 > 1) || (worn % 10 > 1)))
                    {
                        rlv_command += "detachall:" + ROOT_FOLDER + "/" + folder + "=force,";
                    }
                }

                llOwnerSay(rlv_command + "attachallover:" + ROOT_FOLDER + "/" + g_wanted_folder + "=force");

                if (g_reopen_menu)
                {
                    g_refresh_time = llGetTime() + REFRESH_WAIT;
                    llSetTimerEvent(0.5);
                }

                g_reopen_menu = FALSE;
            }
            else if (question == "strip")
            {
                // What is worn now, without the collar and the body parts
                list attachments = llGetAttachedList(llGetOwner());
                g_worn_items = [];

                for (i = 0; i < llGetListLength(attachments); ++i)
                {
                    if (llList2String(attachments, i) != llLinksetDataRead("$collar_key"))
                    {
                        g_worn_items += [llList2String(attachments, i)];
                    }
                }

                for (i = 0; i < llStringLength(msg); ++i)
                {
                    if ((llGetSubString(msg, i, i) == "1") && ((i < 9) || (i > 12)))
                    {
                        g_worn_items += [llList2String(LAYERS, i)];
                    }
                }

                // It didn't come off
                if ((g_taking_off != "") && (llListFindList(g_worn_items, [g_taking_off]) != -1))
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        get_item_name(g_taking_off) + " stays on: it's locked.",
                        g_menu_user
                    );
                }

                g_taking_off = "";
                if (g_first_shown >= llGetListLength(g_worn_items)) g_first_shown = 0;
                open_dialog(g_menu_user);
            }
            else if (question == "list")
            {
                // The folder and everything in it: "|worn,name|worn,..."
                if (msg == "")
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        "There's no #RLV/" + ROOT_FOLDER + "/" + g_path + " folder.",
                        g_menu_user
                    );
                    g_menu_view = VIEW_MAIN;
                }
                else
                {
                    parts = llParseStringKeepNulls(msg, [","], []);
                    g_path_worn = llGetSubString(llList2String(parts, 0), -2, -1);
                    g_folders = [];

                    for (i = 1; i < llGetListLength(parts); ++i)
                    {
                        string folder = llList2String(parts, i);
                        integer bar = llSubStringIndex(folder, "|");
                        if ((bar > 0) && (llStringLength(folder) == bar + 3))
                        {
                            g_folders += [
                                llGetSubString(folder, 0, bar - 1), llGetSubString(folder, bar + 1, -1)
                            ];
                        }
                    }

                    // A folder without folders in it, or an outfit, opens its options
                    if ((llSubStringIndex(g_path, "/") != -1) &&
                        ((g_folders == []) ||
                            ((llSubStringIndex(
                                g_path, llList2String(SECTION_FOLDERS, SECTION_OUTFITS) + "/"
                            ) == 0) && (llGetSubString(g_path_worn, 0, 0) != "0"))))
                    {
                        if (g_menu_view == VIEW_FOLDERS) g_options_from_list = FALSE;
                        g_menu_view = VIEW_OPTIONS;
                    }
                }

                open_dialog(g_menu_user);
            }

            return;
        }

        if (!has_access(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
        }
        else
        {
            handle_button(id, msg);
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == WARDROBE_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            integer action_index = llListFindList(
                ["strip", "outfit", "wear", "remove"], [llToLower(llList2String(words, 0))]
            );
            string folder = llDumpList2String(llDeleteSubList(words, 0, 0), " ");

            if (!has_access(id))
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
            }
            else if ((action_index == -1) || ((action_index > 0) && (folder == "")))
            {
                g_menu_view = VIEW_MAIN;
                open_dialog(id);
            }
            else if ((action_index > 0) &&
                ((llSubStringIndex(folder, ",") != -1) ||
                    (llSubStringIndex(folder, "=") != -1) ||
                    (llSubStringIndex(folder, "|") != -1)))
            {
                // These would add RLV commands of their own
                llMessageLinked(
                    LINK_THIS, SAY_ERROR, "A folder's name can't have a comma, = or | in it.", id
                );
            }
            else
            {
                g_reopen_menu = FALSE;
                string path = llList2String(
                    [
                        "*",
                        llList2String(SECTION_FOLDERS, SECTION_OUTFITS) + "/" + folder,
                        llList2String(SECTION_FOLDERS, SECTION_GEAR) + "/" + folder,
                        llList2String(SECTION_FOLDERS, SECTION_GEAR) + "/" + folder
                    ],
                    action_index
                );
                string action = llList2String(["outfit", "outfit", "wear", "remove"], action_index);

                if ((action_index > 1) && is_rlv_active() && (g_changing_to == ""))
                {
                    // See if the folder exists first
                    g_wanted_folder = path;
                    g_changed_by = id;
                    ask_rlv(action, "getinvworn:" + ROOT_FOLDER + "/" + path);
                }
                else
                {
                    change_wardrobe(id, action, path);
                }
            }
        }
        else if (num == MEMORY_REPORT)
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
    }
}
