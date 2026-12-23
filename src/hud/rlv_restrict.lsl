// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_restrict.lsl
//
//  The Restrictions menu (RLV → Restrictions).
//
//  The restrictions come from a notecard, one on each line:
//
//    Category | Label | command
//
//  They are copied to linkset data and read from there one at a time. All
//  of them together don't fit in the script's memory.
//
//  A restriction works while the collar is locked. It remembers the rank of
//  who turned it on: only that rank or a higher one can turn it off.
//
//  A plugin (Timer, AntiAFK, Proximity) can open this menu to choose a list
//  of its own: "for:<plugin>". Nothing is turned on then, the plugin does
//  that with $rlv_cmds:<plugin> when it needs to.
//
//  Chat: rlv add|rem <restriction>
//
//  Saved in linkset data:
//    $rlv_cats           the categories: "A,B,C"
//    $rlv_def:<cat>:<n>  restriction 1 to 9 of a category: "Label|command"
//    $rlv_nc             the notecard this came from
//    $rlv_on:<label>     turned on, with the rank of who did it
//    $rlv_val:<label>    a value typed in with ✎
//    $rlv_set:<plugin>   the labels chosen for a plugin: "|label|label|"
//    $rlv_cmds:<plugin>  the same as RLV commands
//    $rlv_secure         "0" = without "_sec" (the RLV menu's Secure button)
//    rlv_req:menu        everything that is on, for rlv_core.lsl
//    $rlv_menu_ranks     the rank of each of those
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  NOTECARD            = "RLV Restrictions";
integer MAX_PER_CATEGORY    = 9;  // the category menu has 9 buttons for them
integer CATEGORIES_PER_PAGE = 3;

// Where the plugins keep the rank of who set them: [plugin, data key, place of the rank]
list PLUGIN_RANKS = ["timer", "$timer_now", 5, "antiafk", "$antiafk", 9, "proximity", "$proximity", 5];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_MENU                  = 3000;      // opens the RLV menu
integer RLV_RESTRICTIONS_MENU     = 3001;      // opens this menu, "for:<plugin>" for a plugin's own list
integer RLV_SECURE                = 3005;      // Secure was changed
integer COLLAR_SYNC               = 6000;      // the worn collar said hello. It can have a new key
integer CHAT_COMMAND              = 7000;      // a chat command, id = who said it
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
list   ARROWS  = [" ▲", "▲", "▲ "];  // different labels, to know which one was pressed

integer STAGE_MAIN     = 0;
integer STAGE_CATEGORY = 1;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu
integer g_menu_channel;
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;
string  g_for_plugin     = "";  // "" = the collar's own restrictions
integer g_first_category;       // on this page
string  g_open_category  = "";
integer g_is_modify_mode = FALSE;

// The ✎ text box
integer g_text_channel;
integer g_text_listener;
string  g_editing_label = "";

list g_categories;

// Reading the notecard
integer g_is_loading;
integer g_load_line;
integer g_load_count;
key     g_load_query;
string  g_load_labels;  // "|label|label|"

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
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

// A restriction that is on can only be changed by the rank that turned it on, or higher.
integer can_change(key id, string label)
{
    string needed = llLinksetDataRead("$rlv_on:" + label);
    if (needed == "" || id == llGetOwner()) return TRUE;
    integer rank = (integer)needed;
    if (get_rank(id) >= rank) return TRUE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";

    return (rank > 0 &&
        llSubStringIndex(users, ",2,") == -1 &&
        (rank == 2 || llSubStringIndex(users, ",1,") == -1));
}

// Why id can't use the restrictions now, or "".
string get_refusal(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    string id_entry = "," + (string)id + ",";
    integer has_access = TRUE;

    if (llSubStringIndex(users, id_entry + "2,") == -1 && llSubStringIndex(users, id_entry + "1,") == -1)
    {
        if (llSubStringIndex(users, id_entry + "0,") != -1)
        {
            has_access = (id == llGetOwner() &&
                llSubStringIndex(users, ",2,") == -1 &&
                llLinksetDataRead("$captured") == "");
        }
        else if (id != llGetOwner())
        {
            has_access = (llLinksetDataRead("$auth_public") == "1" ||
                (llLinksetDataRead("$auth_friends") == "1" && llIsFriend(id)) ||
                (llLinksetDataRead("$auth_group") == "1" && llSameGroup(id)));
        }
    }

    if (!has_access) return "You don't have access to this collar.";
    if (id == llGetOwner() &&
        llLinksetDataRead("$lock_status") == "1" &&
        llSubStringIndex(users, id_entry + "2,") == -1 &&
        (llSubStringIndex(users, ",2,") != -1 ||
            (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
            llLinksetDataRead("$captured") != ""))
    {
        return "The collar is locked tight.";
    }

    return "";
}

// Why ✎ can't change this restriction now, or "". The typed values also count for the plugins, so
// changing one could be a way out.
string get_hold_reason(string label, key id)
{
    integer is_wearer = (id == llGetOwner());
    if ((!is_wearer) && (llLinksetDataRead("$lock_status") != "1")) return "";
    integer rank = get_rank(id);
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    list plugin_lists = llLinksetDataFindKeys("^\\$rlv_set:", 0, 0);
    integer i;

    for (i = 0; i < llGetListLength(plugin_lists); ++i)
    {
        string plugin = llGetSubString(llList2String(plugin_lists, i), 9, -1);
        if (llSubStringIndex(llLinksetDataRead("$rlv_set:" + plugin), "|" + label + "|") != -1 &&
            llLinksetDataRead("rlv_req:" + plugin) != "")
        {
            integer is_held = is_wearer;
            integer rank_index = llListFindList(PLUGIN_RANKS, [plugin]);
            if ((!is_held) && (rank_index != -1))
            {
                integer plugin_rank = (integer)llList2String(
                    llParseStringKeepNulls(
                        llLinksetDataRead(llList2String(PLUGIN_RANKS, rank_index + 1)), ["|"], []
                    ),
                    llList2Integer(PLUGIN_RANKS, rank_index + 2)
                );
                is_held = ((rank < plugin_rank) &&
                    ((plugin_rank <= 0) ||
                        (llSubStringIndex(users, ",2,") != -1) ||
                        ((plugin_rank == 1) && (llSubStringIndex(users, ",1,") != -1))));
            }

            if (is_held)
            {
                return llLinksetDataRead("plugin_" + plugin) + " is holding this right now.";
            }
        }
    }

    return "";
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RESTRICTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// "Label|command", or "" when there are no more.
string get_restriction(string category, integer number)
{
    return llLinksetDataRead("$rlv_def:" + category + ":" + (string)number);
}

string get_label(string restriction)
{
    return llList2String(llParseStringKeepNulls(restriction, ["|"], []), 0);
}

// With the value from ✎, and without "_sec" while Secure is off.
string get_command(string restriction)
{
    list parts = llParseStringKeepNulls(restriction, ["|"], []);
    string label = llList2String(parts, 0);
    string command = llList2String(parts, 1);
    string value = "";
    integer colon = llSubStringIndex(command, ":");

    if (colon > 0)
    {
        // llGetSubString would give the whole command when nothing comes after the ":"
        value = llDeleteSubString(command, 0, colon);
        command = llGetSubString(command, 0, colon - 1);
        string typed_value = llLinksetDataRead("$rlv_val:" + label);
        if (typed_value != "") value = typed_value;
    }

    if ((llGetSubString(command, -4, -1) == "_sec") && (llLinksetDataRead("$rlv_secure") == "0"))
    {
        command = llDeleteSubString(command, -4, -1);
    }

    if (value != "") command += ":" + value;

    return command;
}

// TRUE when it's on, or in the plugin's list.
integer is_chosen(string label)
{
    if (g_for_plugin == "") return (llLinksetDataRead("$rlv_on:" + label) != "");
    return (llSubStringIndex(llLinksetDataRead("$rlv_set:" + g_for_plugin), "|" + label + "|") != -1);
}

// FALSE when id's rank is too low.
integer set_chosen(string label, integer turn_on, key id)
{
    if (g_for_plugin == "")
    {
        if (!can_change(id, label)) return FALSE;
        if (turn_on) llLinksetDataWrite("$rlv_on:" + label, (string)get_rank(id));
        else llLinksetDataDelete("$rlv_on:" + label);
        return TRUE;
    }

    string data_key = "$rlv_set:" + g_for_plugin;
    string labels = llLinksetDataRead(data_key);
    if (labels == "") labels = "|";
    integer position = llSubStringIndex(labels, "|" + label + "|");
    if (turn_on && (position == -1))
    {
        labels += label + "|";
    }
    else if ((!turn_on) && (position != -1))
    {
        labels = llDeleteSubString(labels, position, position + llStringLength(label));
    }

    llLinksetDataWrite(data_key, labels);

    return TRUE;
}

// Makes the commands for rlv_core.lsl and for every plugin's list.
save_restrictions()
{
    // The lists need the room. The next MEMORY_REPORT lowers it again
    llSetMemoryLimit(65536);
    string commands = "";
    string ranks = "";
    list plugin_lists = llLinksetDataFindKeys("^\\$rlv_set:", 0, 0);
    integer plugin_count = llGetListLength(plugin_lists);
    list plugin_labels = [];
    list plugin_commands = [];
    integer i;

    for (i = 0; i < plugin_count; ++i)
    {
        plugin_labels += [llLinksetDataRead(llList2String(plugin_lists, i))];
        plugin_commands += [""];
    }

    integer category_count = llGetListLength(g_categories);
    integer category_index;
    for (category_index = 0; category_index < category_count; ++category_index)
    {
        string category = llList2String(g_categories, category_index);
        integer number;
        for (number = 1; number <= MAX_PER_CATEGORY; ++number)
        {
            string restriction = get_restriction(category, number);
            if (restriction == "")
            {
                number = MAX_PER_CATEGORY;
            }
            else
            {
                string label = get_label(restriction);

                // "$self" is the worn collar
                string command = get_command(restriction);
                integer position = llSubStringIndex(command, "$self");

                if (position != -1)
                {
                    string collar_id = llLinksetDataRead("$collar_key");
                    if (collar_id == "") collar_id = (string)llGetKey();
                    command = llInsertString(
                        llDeleteSubString(command, position, position + 4), position, collar_id
                    );
                }

                string rank = llLinksetDataRead("$rlv_on:" + label);
                if (rank != "")
                {
                    if (commands != "")
                    {
                        commands += ",";
                        ranks += ",";
                    }

                    commands += command;
                    ranks += rank;
                }

                for (i = 0; i < plugin_count; ++i)
                {
                    if (llSubStringIndex(llList2String(plugin_labels, i), "|" + label + "|") != -1)
                    {
                        plugin_commands = llListReplaceList(
                            plugin_commands, [llList2String(plugin_commands, i) + "," + command], i, i
                        );
                    }
                }
            }
        }
    }

    for (i = 0; i < plugin_count; ++i)
    {
        string data_key = "$rlv_cmds:" + llGetSubString(llList2String(plugin_lists, i), 9, -1);
        string commands_text = llDeleteSubString(llList2String(plugin_commands, i), 0, 0);
        if (commands_text == "") llLinksetDataDelete(data_key);
        else if (llLinksetDataRead(data_key) != commands_text) llLinksetDataWrite(data_key, commands_text);
    }

    if (ranks != llLinksetDataRead("$rlv_menu_ranks")) llLinksetDataWrite("$rlv_menu_ranks", ranks);

    if (commands != llLinksetDataRead("rlv_req:menu"))
    {
        llLinksetDataWrite("rlv_req:menu", commands);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// NOTECARD
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Reads the notecard when it's a new one.
check_notecard()
{
    if (llGetInventoryType(NOTECARD) != INVENTORY_NOTECARD)
    {
        if (g_categories == [])
        {
            send_message(
                llGetOwner(), "The " + NOTECARD + " notecard is missing, so RLV → Restrictions is empty."
            );
        }

        return;
    }

    key notecard_id = llGetInventoryKey(NOTECARD);
    if (g_categories == [] ||
        (notecard_id != NULL_KEY && (string)notecard_id != llLinksetDataRead("$rlv_nc")))
    {
        llSetMemoryLimit(65536);
        g_is_loading = TRUE;
        g_load_line = 0;
        g_load_count = 0;
        g_load_labels = "|";
        g_categories = [];
        llLinksetDataDeleteFound("^\\$rlv_def:", "");
        llLinksetDataDelete("$rlv_cats");
        read_line();
    }
}

// The dataserver event gets the line.
read_line()
{
    g_load_query = llGetNotecardLine(NOTECARD, g_load_line);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_main_menu(key id)
{
    g_menu_stage = STAGE_MAIN;

    string first_line = "▸ Version: " + llLinksetDataRead("$item_version");
    if (g_for_plugin != "")
    {
        first_line = "▸ Choosing for → " + llLinksetDataRead("plugin_" + g_for_plugin);
    }

    string description = "\n" + DIVIDER + "\n\n" + first_line + "\n" +
        "▸ Restrictions\n\n" +
        "▸ Loaded RLV Categories";

    integer category_count = llGetListLength(g_categories);
    if (g_first_category >= category_count) g_first_category = 0;

    if (category_count == 0)
    {
        description += "\n  ↳ None (add the '" + NOTECARD + "' notecard)\n";
    }
    else
    {
        description += " (page " + (string)(g_first_category / CATEGORIES_PER_PAGE + 1) + " of " +
            (string)((category_count + CATEGORIES_PER_PAGE - 1) / CATEGORIES_PER_PAGE) + ")\n  ↳ " +
            llDumpList2String(
                llList2List(g_categories, g_first_category, g_first_category + CATEGORIES_PER_PAGE - 1), ", "
            ) +
            "\n";
    }

    integer i;

    description += "\n" + DIVIDER + "\n" +
        "○ → All subcommands are unrestricted\n" +
        "● → One or more subcommands are restricted\n" +
        "▲ → Open subcommands for the category below";

    // Cut the text to what fits in a dialog
    string encoded = llStringToBase64(description);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > 508)
    {
        description = llDeleteSubString(description, -2, -1);
        encoded = llStringToBase64(description);
    }

    list buttons = ["Back", "--", "--", "--", "--", "--"];
    if (g_for_plugin != "") buttons = llListReplaceList(buttons, ["Clear"], 5, 5);
    if (g_first_category > 0) buttons = llListReplaceList(buttons, ["◀"], 1, 1);

    if (g_first_category + CATEGORIES_PER_PAGE < category_count)
    {
        buttons = llListReplaceList(buttons, ["▶"], 2, 2);
    }

    list category_buttons = [];
    list arrow_buttons = [];

    for (i = 0; i < CATEGORIES_PER_PAGE; ++i)
    {
        if (g_first_category + i < category_count)
        {
            string category = llList2String(g_categories, g_first_category + i);

            // ● when at least one restriction in the category is on
            string circle = "○";
            integer number;

            for (number = 1; number <= MAX_PER_CATEGORY; ++number)
            {
                string restriction = get_restriction(category, number);
                if (restriction == "")
                {
                    number = MAX_PER_CATEGORY;
                }
                else if (is_chosen(get_label(restriction)))
                {
                    circle = "●";
                    number = MAX_PER_CATEGORY;
                }
            }

            category_buttons += [circle + " " + category];
            arrow_buttons += [llList2String(ARROWS, i)];
        }
        else
        {
            category_buttons += ["--"];
            arrow_buttons += ["--"];
        }
    }

    llDialog(id, description, buttons + category_buttons + arrow_buttons, g_menu_channel);
}

open_category_menu(key id)
{
    g_menu_stage = STAGE_CATEGORY;

    string description = "\n" + DIVIDER + "\n\n";
    string modify_button = "✎ ○";
    if (g_is_modify_mode) modify_button = "✎ ●";
    list buttons = ["Back", "--", modify_button];
    integer has_ended = FALSE;
    integer number;

    for (number = 1; number <= MAX_PER_CATEGORY; ++number)
    {
        string restriction = get_restriction(g_open_category, number);
        if (restriction == "")
        {
            buttons += ["--"];
            has_ended = TRUE;
        }
        else
        {
            string command = get_command(restriction);

            // Only a command with a ":" can have a value
            integer colon = llSubStringIndex(
                llList2String(llParseStringKeepNulls(restriction, ["|"], []), 1), ":"
            );

            if (!has_ended)
            {
                string marker = "";
                if (colon != -1)
                {
                    string value = "";
                    integer position = llSubStringIndex(command, ":");
                    if (position != -1) value = llGetSubString(command, position + 1, -1);

                    if (value == "" || llStringLength(value) > 7 || llSubStringIndex(value, "$self") != -1)
                    {
                        marker = " ✎";
                    }
                    else
                    {
                        marker = " ✎ (" + value + ")";
                    }
                }

                description += (string)number + " → " + get_label(restriction) + marker + "\n";
            }

            string button = (string)number + " ○";
            if (is_chosen(get_label(restriction))) button = (string)number + " ●";
            if (g_is_modify_mode && colon != -1) button = (string)number + " ✎";
            buttons += [button];
        }
    }

    string mode_text = "Toggle";
    if (g_is_modify_mode) mode_text = "Modify";

    description += "\n" + DIVIDER + "\n" +
        "Mode: " + mode_text + "\n" +
        "○ → Subcommand is not restricted\n" +
        "● → Subcommand is restricted";

    // Cut the text to what fits in a dialog
    string encoded = llStringToBase64(description);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > 508)
    {
        description = llDeleteSubString(description, -2, -1);
        encoded = llStringToBase64(description);
    }

    llDialog(id, description, buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_main_menu(key id, string msg, string hold_reason)
{
    if (msg == "Back")
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
        llListenRemove(g_text_listener);
        g_text_listener = 0;
        g_editing_label = "";

        // Back to the plugin, or to the RLV menu
        if (g_for_plugin != "")
        {
            llMessageLinked(
                LINK_THIS, (integer)llLinksetDataRead("plugin_" + g_for_plugin + "_channel"), "rlv", id
            );
        }
        else
        {
            llMessageLinked(LINK_THIS, RLV_MENU, "", id);
        }

        g_for_plugin = "";
        return;
    }

    if ((msg == "Clear") && (g_for_plugin != ""))
    {
        // Empty the plugin's list
        if (hold_reason != "")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, hold_reason, id);
        }
        else
        {
            llLinksetDataWrite("$rlv_set:" + g_for_plugin, "|");
            save_restrictions();
        }
    }
    else if (msg == "◀")
    {
        g_first_category -= CATEGORIES_PER_PAGE;
        if (g_first_category < 0) g_first_category = 0;
    }
    else if (msg == "▶")
    {
        if (g_first_category + CATEGORIES_PER_PAGE < llGetListLength(g_categories))
        {
            g_first_category += CATEGORIES_PER_PAGE;
        }
    }
    else if (llListFindList(ARROWS, [msg]) != -1)
    {
        // The arrow opens the category below it
        string category = llList2String(g_categories, g_first_category + llListFindList(ARROWS, [msg]));
        if (category != "")
        {
            g_open_category = category;
            open_category_menu(id);
            return;
        }
    }
    else if (llSubStringIndex(msg, "○ ") == 0 || llSubStringIndex(msg, "● ") == 0)
    {
        // A category button turns all of it on, or off when anything in it is on
        string category = llGetSubString(msg, 2, -1);
        if (llListFindList(g_categories, [category]) != -1)
        {
            integer turn_on = TRUE;
            integer number;
            for (number = 1; number <= MAX_PER_CATEGORY; ++number)
            {
                string restriction = get_restriction(category, number);
                if (restriction == "")
                {
                    number = MAX_PER_CATEGORY;
                }
                else if (is_chosen(get_label(restriction)))
                {
                    turn_on = FALSE;
                    number = MAX_PER_CATEGORY;
                }
            }

            integer was_refused = FALSE;
            integer first_number = 1;
            if (hold_reason != "") first_number = MAX_PER_CATEGORY + 1;

            for (number = first_number; number <= MAX_PER_CATEGORY; ++number)
            {
                string restriction = get_restriction(category, number);
                if (restriction == "") number = MAX_PER_CATEGORY;
                else if (!set_chosen(get_label(restriction), turn_on, id)) was_refused = TRUE;
            }

            if (hold_reason != "") llMessageLinked(LINK_THIS, SAY_DENIED, hold_reason, id);

            if (was_refused)
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
            }

            save_restrictions();
        }
    }

    open_main_menu(id);

    return;
}

handle_text_input(key id, string msg, string hold_reason)
{
    llListenRemove(g_text_listener);
    g_text_listener = 0;

    if (g_editing_label != "")
    {
        string value = llStringTrim(msg, STRING_TRIM);
        if (hold_reason == "") hold_reason = get_hold_reason(g_editing_label, id);

        // These would break the list of commands
        if (llSubStringIndex(value, ",") != -1 ||
            llSubStringIndex(value, "=") != -1 ||
            llSubStringIndex(value, "|") != -1)
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "That value can't contain , = or |", id);
        }
        else if (hold_reason != "")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, hold_reason, id);
        }
        else if (!can_change(id, g_editing_label))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
        }
        else
        {
            // Blank is the notecard's value again
            if (value == "") llLinksetDataDelete("$rlv_val:" + g_editing_label);
            else llLinksetDataWrite("$rlv_val:" + g_editing_label, value);
            save_restrictions();
        }

        g_editing_label = "";
        open_category_menu(id);
    }

    return;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CHAT COMMANDS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_chat_command(key id, string msg)
{
    list words = llParseString2List(llToLower(msg), [" "], []);
    string action = llList2String(words, 1);
    string wanted = llDumpList2String(llDeleteSubList(words, 0, 1), " ");

    if (llList2String(words, 0) != "rlv" || (action != "add" && action != "rem") || wanted == "")
    {
        return;
    }

    string reason = get_refusal(id);
    if (reason != "")
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, reason, id);
        return;
    }

    reason = "RLV isn't active.";

    if (llLinksetDataRead("$rlv_enabled") != "0" && llLinksetDataRead("$rlv_detected") == "1")
    {
        reason = "";
    }

    if (g_is_loading)
    {
        reason = "Still loading. Try again in a moment.";
        read_line();
    }

    // Find it by its label or its command, with or without "_sec"
    string label = "";
    integer count = llGetListLength(g_categories);
    integer category_index;

    for (category_index = 0; category_index < count && reason == ""; ++category_index)
    {
        integer number;
        for (number = 1; number <= MAX_PER_CATEGORY; ++number)
        {
            string restriction = get_restriction(llList2String(g_categories, category_index), number);
            if (restriction == "")
            {
                number = MAX_PER_CATEGORY;
            }
            else if (label == "")
            {
                string command = llList2String(llParseStringKeepNulls(restriction, ["|"], []), 1);
                integer colon = llSubStringIndex(command, ":");
                if (colon != -1) command = llDeleteSubString(command, colon, -1);

                if (llGetSubString(command, -4, -1) == "_sec")
                {
                    command = llDeleteSubString(command, -4, -1);
                }

                command = llToLower(command);
                if (llToLower(get_label(restriction)) == wanted ||
                    command == wanted ||
                    command + "_sec" == wanted)
                {
                    label = get_label(restriction);
                }
            }
        }
    }

    if (reason == "" && label == "") reason = "There's no restriction called " + wanted + ".";

    if (reason != "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, reason, id);
    }
    else if (!can_change(id, label))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
    }
    else
    {
        // It keeps the rank of who turned it on first
        if (action == "rem")
        {
            llLinksetDataDelete("$rlv_on:" + label);
        }
        else if (llLinksetDataRead("$rlv_on:" + label) == "")
        {
            llLinksetDataWrite("$rlv_on:" + label, (string)get_rank(id));
        }

        save_restrictions();
        send_message(id, label + " → " + llList2String(["off", "on"], action == "add"));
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
        g_text_channel = g_menu_channel - 1;

        // Left over from older versions
        llLinksetDataDelete("$rlv_menu");
        llLinksetDataDeleteFound("^\\$rlv_sec:", "");
        g_categories = llParseString2List(llLinksetDataRead("$rlv_cats"), [","], []);
        check_notecard();
        if (!g_is_loading) save_restrictions();
    }

    attach(key id)
    {
        if (id == NULL_KEY) return;

        // Taken off while reading the notecard: go on. Otherwise the collar can have a new key
        if (g_is_loading) read_line();
        else save_restrictions();
    }

    dataserver(key query_id, string data)
    {
        if (query_id != g_load_query) return;

        // The end of the notecard
        if (data == EOF)
        {
            g_is_loading = FALSE;
            llLinksetDataWrite("$rlv_cats", llDumpList2String(g_categories, ","));
            llLinksetDataWrite("$rlv_nc", (string)llGetInventoryKey(NOTECARD));

            // Forget everything about restrictions that aren't in it any more
            integer i;
            for (i = 0; i < 2; ++i)
            {
                string pattern = llList2String(["^\\$rlv_on:", "^\\$rlv_val:"], i);
                integer index = 0;
                list found = llLinksetDataFindKeys(pattern, 0, 1);

                while (found != [])
                {
                    string data_key = llList2String(found, 0);
                    if (llSubStringIndex(
                        g_load_labels,
                        "|" + llGetSubString(data_key, llSubStringIndex(data_key, ":") + 1, -1) + "|"
                    ) != -1)
                    {
                        ++index;
                    }
                    else
                    {
                        llLinksetDataDelete(data_key);
                    }

                    found = llLinksetDataFindKeys(pattern, index, 1);
                }
            }

            g_load_labels = "";

            save_restrictions();
            return;
        }

        // One line: "Category | Label | command"
        string line = llStringTrim(data, STRING_TRIM);
        if (line != "" && llGetSubString(line, 0, 0) != "#")
        {
            string problem = "";
            list parts = llParseStringKeepNulls(line, ["|"], []);
            string category = llStringTrim(llList2String(parts, 0), STRING_TRIM);
            string label = llStringTrim(llList2String(parts, 1), STRING_TRIM);
            string command = llStringTrim(llList2String(parts, 2), STRING_TRIM);

            if (llGetListLength(parts) != 3 || category == "" || label == "" || command == "")
            {
                problem = "write it as 'Category | Label | command'.";
            }
            else if (llSubStringIndex(command, ",") != -1 || llSubStringIndex(command, "=") != -1)
            {
                problem = "a command can't contain , or =";
            }
            else if (llListFindList(g_categories, [category]) == -1)
            {
                // A button is 24 bytes at most
                string encoded = llStringToBase64("○ " + category);
                if (llStringLength(encoded) / 4 * 3 -
                    (llGetSubString(encoded, -1, -1) == "=") -
                    (llGetSubString(encoded, -2, -2) == "=") > 24 ||
                    llSubStringIndex(category, ",") != -1)
                {
                    problem = "category names must be 20 characters or less, without commas.";
                }
                else
                {
                    g_categories += [category];
                }
            }

            if (problem == "")
            {
                integer number = 1;
                while (number <= MAX_PER_CATEGORY && get_restriction(category, number) != "")
                {
                    ++number;
                }

                if (number > MAX_PER_CATEGORY)
                {
                    problem = "'" + category + "' already has " + (string)MAX_PER_CATEGORY + " restrictions.";
                }
                else
                {
                    llLinksetDataWrite("$rlv_def:" + category + ":" + (string)number, label + "|" + command);
                    g_load_labels += label + "|";
                    ++g_load_count;
                }
            }

            if (problem != "")
            {
                send_message(
                    llGetOwner(),
                    "'" + NOTECARD + "' line " + (string)(g_load_line + 1) + " skipped: " + problem
                );
            }
        }

        ++g_load_line;
        read_line();
    }

    listen(integer channel, string name, key id, string msg)
    {
        if ((channel != g_menu_channel && channel != g_text_channel) || id != g_menu_user) return;

        // The notecard was changed while the menu was open
        if (g_is_loading)
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Still loading. Try again in a moment.", id);
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            llListenRemove(g_text_listener);
            g_text_listener = 0;
            g_editing_label = "";
            return;
        }

        // Their access can change while the menu is open
        string reason = get_refusal(id);
        if (reason != "")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, reason, id);
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            llListenRemove(g_text_listener);
            g_text_listener = 0;
            g_editing_label = "";
            return;
        }

        // The wearer can't change a plugin's list while the plugin holds them with it
        string hold_reason = "";
        if ((g_for_plugin != "") &&
            (id == llGetOwner()) &&
            (llLinksetDataRead("rlv_req:" + g_for_plugin) != ""))
        {
            hold_reason = llLinksetDataRead("plugin_" + g_for_plugin) + " is holding these right now.";
        }

        if (channel == g_text_channel)
        {
            handle_text_input(id, msg, hold_reason);
            return;
        }

        if (g_menu_stage == STAGE_MAIN)
        {
            handle_main_menu(id, msg, hold_reason);
            return;
        }

        // The menu of one category
        if (msg == "Back")
        {
            g_is_modify_mode = FALSE;
            open_main_menu(id);
            return;
        }

        if (msg == "✎ ○" || msg == "✎ ●")
        {
            g_is_modify_mode = !g_is_modify_mode;
            open_category_menu(id);
            return;
        }

        list parts = llParseString2List(msg, [" "], []);
        integer number = (integer)llList2String(parts, 0);
        string restriction = "";

        if (number >= 1 && number <= MAX_PER_CATEGORY)
        {
            restriction = get_restriction(g_open_category, number);
        }

        if (restriction != "")
        {
            string command = llList2String(llParseStringKeepNulls(restriction, ["|"], []), 1);
            string label = get_label(restriction);
            integer colon = llSubStringIndex(command, ":");

            if (g_is_modify_mode && (colon > 0))
            {
                if (hold_reason == "") hold_reason = get_hold_reason(label, id);

                if (hold_reason != "")
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, hold_reason, id);
                }
                else if (!can_change(id, label))
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
                }
                else
                {
                    // The text box answers on its own channel, so the menu keeps working
                    g_editing_label = label;
                    llListenRemove(g_text_listener);
                    g_text_listener = llListen(g_text_channel, "", id, "");
                    llTextBox(
                        id,
                        "\nChanging: " + g_editing_label + " (" + llGetSubString(command, 0, colon - 1) +
                            ")" +
                            "\n\nType a new value, or leave it blank for the default:",
                        g_text_channel
                    );
                    return;
                }
            }
            else if (!g_is_modify_mode)
            {
                // ○ turns it on, ● turns it off
                if (hold_reason != "")
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, hold_reason, id);
                }
                else if (!set_chosen(label, llList2String(parts, 1) == "○", id))
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "Someone with a higher rank set this.", id);
                }

                save_restrictions();
            }
        }

        open_category_menu(id);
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

            return;
        }

        if (num == RLV_SECURE)
        {
            if (!g_is_loading) save_restrictions();
            return;
        }

        if (num == COLLAR_SYNC)
        {
            if (!g_is_loading) save_restrictions();
            return;
        }

        if (num == CHAT_COMMAND)
        {
            handle_chat_command(id, str);
            return;
        }

        if (num == RLV_RESTRICTIONS_MENU)
        {
            // A plugin opens the menu for its own list
            g_for_plugin = "";
            if (llGetSubString(str, 0, 3) == "for:") g_for_plugin = llGetSubString(str, 4, -1);

            if (g_is_loading)
            {
                llMessageLinked(LINK_THIS, SAY_ERROR, "Still loading. Try again in a moment.", id);
                read_line();
                if (g_for_plugin == "") llMessageLinked(LINK_THIS, RLV_MENU, "", id);
                return;
            }

            llListenRemove(g_menu_listener);
            llListenRemove(g_text_listener);
            g_text_listener = 0;
            g_editing_label = "";
            g_menu_listener = llListen(g_menu_channel, "", id, "");
            g_menu_user = id;

            g_first_category = 0;
            g_is_modify_mode = FALSE;
            open_main_menu(id);
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with nothing turned on
            llLinksetDataDeleteFound("^\\$rlv_(on|val|set|cmds):", "");
            llLinksetDataDelete("rlv_req:menu");
            llLinksetDataDelete("$rlv_menu_ranks");
            llResetScript();
        }

        if (g_is_loading)
        {
            // The answer can get lost on the way
            if (change & CHANGED_REGION) read_line();
        }
        else if (change & CHANGED_INVENTORY)
        {
            check_notecard();
        }
    }
}
