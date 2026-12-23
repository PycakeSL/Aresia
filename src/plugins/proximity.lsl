// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  proximity.lsl   (in-world name: "*proximity")
//
//  Puts restrictions on or takes them off when an owner is near.
//
//    Mode          Apply: they are on while an owner is near.
//                  Lift: they are on while no owner is near.
//    Range         how near, in metres, or the whole region.
//    Trust Counts  trust users count as near too.
//    Tell Wearer   tells the wearer when someone comes near or leaves.
//    Restrictions  opens RLV → Restrictions to choose them.
//
//  Chat: proximity on | off | mode | range | trust | tell
//
//  Saved in linkset data:
//    $proximity           on|mode|range|trust counts|tell wearer|set by rank
//    $rlv_set:proximity   the chosen restrictions
//    $rlv_cmds:proximity  their RLV commands (made by rlv_restrict.lsl)
//    rlv_req:proximity    those commands, while they are on
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME      = "Proximity";             // the button on the Plugins page
integer PROXIMITY_LINK   = 8700;                    // this plugin's link number
float   CHECK_INTERVAL   = 5.0;                     // seconds between checks
integer LEAVE_DELAY      = 30;                      // seconds before someone counts as gone, so the edge of the range doesn't flicker
list    RANGE_BUTTONS    = [5, 10, 20, 30, 50, 0];  // metres, 0 = Region, 6 at most
integer MAX_RANGE        = 255;                     // longest range that can be typed, in metres
string  DEFAULT_SETTINGS = "0|0|20|0|1|0";          // same order as $proximity above
string  HELP_NOTECARD    = "~Proximity_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_RESTRICTIONS_MENU     = 3001;      // "for:proximity" lets you choose the restrictions there
integer CHAT_COMMAND              = 7000;      // "plugins" opens the Plugins page
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$proximity";

integer SETTING_ENABLED      = 0;
integer SETTING_MODE         = 1;  // "0" = Apply, "1" = Lift
integer SETTING_RANGE        = 2;
integer SETTING_TRUST_COUNTS = 3;
integer SETTING_TELL_WEARER  = 4;
integer SETTING_SET_BY       = 5;  // "2" = an owner, "0" = the wearer

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string NAME_LINK = "secondlife:///app/agent/";  // + key + "/about": viewers show the person's name
string DIVIDER   = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
list EMPTY_BUTTONS = [
    "--", "--", "--",
    "--", "--", "--",
    "--", "--", "--",
    "--", "--", "--"
];

integer STAGE_MAIN  = 0;
integer STAGE_RANGE = 1;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
string  g_person_near;   // "" = nobody
integer g_last_seen_time;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS AND ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One part of $proximity.
string get_setting(integer index)
{
    string saved = llLinksetDataRead(DATA_SETTINGS);
    if (saved == "") saved = DEFAULT_SETTINGS;

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

save_setting(integer index, string value)
{
    string saved = llLinksetDataRead(DATA_SETTINGS);
    if (saved == "") saved = DEFAULT_SETTINGS;
    llLinksetDataWrite(
        DATA_SETTINGS,
        llDumpList2String(
            llListReplaceList(llParseStringKeepNulls(saved, ["|"], []), [value], index, index), "|"
        )
    );
}

// 2 = owner (or the wearer while there is no owner), 1 = trust or the wearer, 0 = anyone else.
integer get_access_level(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if ((llSubStringIndex(users, "," + (string)id + ",2,") != -1) ||
        ((id == llGetOwner()) && (llSubStringIndex(users, ",2,") == -1)))
    {
        return 2;
    }

    return ((id == llGetOwner()) || (llSubStringIndex(users, "," + (string)id + ",1,") != -1));
}

// Owners can always change it. The wearer can too, unless an owner set it up.
integer can_change_settings(key id)
{
    return ((get_access_level(id) == 2) ||
        ((id == llGetOwner()) &&
            ((get_setting(SETTING_SET_BY) != "2") || (get_setting(SETTING_ENABLED) != "1"))));
}

// Used by the buttons and the chat commands. FALSE when it was refused or not understood.
integer change_setting(key id, string setting, string value)
{
    if (!can_change_settings(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Proximity.", id);
        return FALSE;
    }

    integer index = llListFindList(["off", "on", "mode", "range", "trust", "tell"], [setting]);
    integer setting_index = llList2Integer([0, 0, 1, 2, 3, 4], index);
    string error_text = "";

    if (index == -1) return FALSE;

    if (index < 2)
    {
        save_setting(SETTING_ENABLED, (string)index);
    }
    else if (setting == "range")
    {
        // A button ("20 m", "Region") or typed ("15", "15m", "region")
        integer range = (integer)value;
        if (llToLower(llStringTrim(value, STRING_TRIM)) == "region")
        {
            save_setting(SETTING_RANGE, "0");
        }
        else if ((range < 1) || (range > MAX_RANGE))
        {
            error_text = "Give a range from 1 to " + (string)MAX_RANGE + " m, or region.";
        }
        else
        {
            save_setting(SETTING_RANGE, (string)range);
        }
    }
    else
    {
        // An empty value switches it
        list choices = ["off", "on"];
        if (setting_index == SETTING_MODE) choices = ["apply", "lift"];
        integer choice = llListFindList(choices, [value]);
        if (value == "") choice = (get_setting(setting_index) != "1");

        if (choice == -1)
        {
            error_text = "Say " + setting + " " + llList2String(choices, 0) + " or " + setting + " " +
                llList2String(choices, 1) + ".";
        }
        else
        {
            save_setting(setting_index, (string)choice);
        }
    }

    if (error_text != "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, error_text, id);
        return FALSE;
    }

    // Remember who set it up: an owner or the wearer
    save_setting(SETTING_SET_BY, (string)(2 * (id != llGetOwner())));
    check_proximity();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// PROXIMITY LOGIC
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Looks who is near, tells the wearer, and puts the restrictions on or off.
check_proximity()
{
    integer now = llGetUnixTime();
    key wearer = llGetOwner();
    string was_near = g_person_near;
    integer is_active = ((get_setting(SETTING_ENABLED) == "1") && (llGetAttached() != 0));

    if (is_active)
    {
        // The first one who is in the region and in range
        string found = "";
        list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
        vector wearer_position = llList2Vector(llGetObjectDetails(wearer, [OBJECT_POS]), 0);
        integer range = (integer)get_setting(SETTING_RANGE);
        integer i;

        for (i = 1; (i < llGetListLength(users)) && (found == ""); i += 2)
        {
            string person = llList2String(users, i - 1);
            string role = llList2String(users, i);
            if (((role == "2") || ((role == "1") && (get_setting(SETTING_TRUST_COUNTS) == "1"))) &&
                (person != (string)wearer))
            {
                list details = llGetObjectDetails((key)person, [OBJECT_POS]);
                if (details != [])
                {
                    if ((!range) || (llVecDist(wearer_position, llList2Vector(details, 0)) <= range))
                    {
                        found = person;
                    }
                }
            }
        }

        if (found != "")
        {
            g_person_near = found;
            g_last_seen_time = now;
        }
        else if (now - g_last_seen_time >= LEAVE_DELAY)
        {
            g_person_near = "";
        }
    }
    else
    {
        g_person_near = "";
    }

    // Apply: on while someone is near. Lift: on while nobody is
    string restrictions = llLinksetDataRead("$rlv_cmds:proximity");
    integer should_restrict = (is_active && ((g_person_near != "") != (get_setting(SETTING_MODE) == "1")));

    if (is_active && (get_setting(SETTING_TELL_WEARER) == "1") && ((was_near == "") != (g_person_near == "")))
    {
        string msg = "Nobody is near now.";
        if (g_person_near != "") msg = NAME_LINK + g_person_near + "/about is near.";

        if (restrictions != "")
        {
            msg += llList2String(
                [" Your restrictions are lifted.", " Your restrictions are on."], should_restrict
            );
        }

        send_message(llGetOwner(), msg);
    }

    if (!should_restrict) restrictions = "";

    if (llLinksetDataRead("rlv_req:proximity") != restrictions)
    {
        if (restrictions == "") llLinksetDataDelete("rlv_req:proximity");
        else llLinksetDataWrite("rlv_req:proximity", restrictions);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer = "Choose what to change.";
    list buttons = llListReplaceList(EMPTY_BUTTONS, ["Back"], 0, 0);
    string range_text = "Region";

    if ((integer)get_setting(SETTING_RANGE)) range_text = get_setting(SETTING_RANGE) + " m";
    integer i;

    if (g_menu_stage == STAGE_MAIN)
    {
        string status = "Off";
        if (get_setting(SETTING_ENABLED) == "1")
        {
            status = "On · nobody near";
            if (g_person_near != "") status = NAME_LINK + g_person_near + "/about near";
        }

        if ((llLinksetDataRead("$rlv_enabled") == "0") || (llLinksetDataRead("$rlv_detected") != "1"))
        {
            status += " · no RLV";
        }

        // How many are chosen, and whether they are on now
        string restriction_text = (string)llGetListLength(llParseString2List(
            llLinksetDataRead("$rlv_cmds:proximity"), [","], []
        )) + " chosen";
        if (restriction_text == "0 chosen")
        {
            restriction_text = "✕";
        }
        else
        {
            restriction_text += llList2String(
                [" · lifted", " · on"], llLinksetDataRead("rlv_req:proximity") != ""
            );
        }

        description += "Plugins → Proximity\n\n▸ Status → " + status +
            "\n  ↳ Mode → " +
            llList2String(["Apply when near", "Lift when near"], get_setting(SETTING_MODE) == "1") +
            "\n  ↳ Range → " + range_text +
            "\n  ↳ Trust Counts → " + llList2String(["✕", "✔"], get_setting(SETTING_TRUST_COUNTS) == "1") +
            "\n  ↳ Tell Wearer → " + llList2String(["✕", "✔"], get_setting(SETTING_TELL_WEARER) == "1") +
            "\n  ↳ Restrictions → " + restriction_text;
        buttons = [
            "Back", "--", "Help",
            "--", "--", llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1"),
            "Trust Counts", "Tell Wearer", "--",
            "Mode", "Range", "Restrictions"
        ];

        if (!can_change_settings(id))
        {
            buttons = llListReplaceList(EMPTY_BUTTONS, ["Back", "--", "Help"], 0, 2);
            footer = "Only an owner can change Proximity.";
        }
    }
    else
    {
        description += "Proximity → Range\n\n  ↳ Range → " + range_text;
        footer = "How near an owner must be. Region: anywhere in " +
            llList2String(["the wearer's", "your"], id == llGetOwner()) + " region.";
        buttons = llListReplaceList(buttons, ["Custom"], 3, 3);

        for (i = 0; (i < llGetListLength(RANGE_BUTTONS)) && (i < 6); ++i)
        {
            string label = "Region";
            if (llList2Integer(RANGE_BUTTONS, i)) label = llList2String(RANGE_BUTTONS, i) + " m";
            buttons = llListReplaceList(
                buttons,
                [label],
                llList2Integer([9, 10, 11, 6, 7, 8], i),
                llList2Integer([9, 10, 11, 6, 7, 8], i)
            );
        }
    }

    llDialog(id, description + "\n\n" + DIVIDER + "\n" + footer, buttons, g_menu_channel);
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)PROXIMITY_LINK);
        llSetTimerEvent(CHECK_INTERVAL);
        check_proximity();
    }

    attach(key id)
    {
        if (id)
        {
            g_person_near = "";
            check_proximity();
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without it
            llLinksetDataDeleteFound("^\\$proximity", "");
            llLinksetDataDeleteFound("^\\$rlv_(set|cmds):proximity$", "");
            llLinksetDataDelete("rlv_req:proximity");
            llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
            llResetScript();
        }
    }

    timer()
    {
        check_proximity();
    }

    linkset_data(integer action, string name, string value)
    {
        // The chosen restrictions changed
        if (name == "$rlv_cmds:proximity") check_proximity();
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (!get_access_level(id))
        {
            llMessageLinked(
                LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Proximity.", id
            );
            return;
        }

        if (msg == "Back")
        {
            if (g_menu_stage != STAGE_MAIN)
            {
                g_menu_stage = STAGE_MAIN;
            }
            else
            {
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
                return;
            }
        }
        else if (msg == "Help")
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
        else if (msg != "--")
        {
            if (!can_change_settings(id))
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Proximity.", id);
            }
            else if (g_menu_stage != STAGE_MAIN)
            {
                if (msg == "Custom")
                {
                    llListenRemove(g_menu_listener);
                    g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                    llTextBox(
                        id,
                        "\n" + DIVIDER +
                            "\n\n▸ Proximity → Range\n\n  ↳ Like → 15 (metres), or region\n  ↳ Up to → " +
                            (string)MAX_RANGE + " m\n\n" +
                            DIVIDER + "\nType the range.",
                        g_menu_channel - 1
                    );
                    return;
                }

                if (change_setting(id, "range", msg)) g_menu_stage = STAGE_MAIN;
            }
            else if (msg == "Range")
            {
                g_menu_stage = STAGE_RANGE;
            }
            else if (msg == "Restrictions")
            {
                // They choose the restrictions there, and Back returns here
                save_setting(SETTING_SET_BY, (string)(2 * (id != llGetOwner())));
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, RLV_RESTRICTIONS_MENU, "for:proximity", id);
                return;
            }
            else
            {
                integer index = llListFindList(
                    ["Disable", "Enable", "Mode", "Trust Counts", "Tell Wearer"], [msg]
                );
                if (index != -1)
                {
                    change_setting(id, llList2String(["off", "on", "mode", "trust", "tell"], index), "");
                }
            }
        }

        open_dialog(id);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == PROXIMITY_LINK)
        {
            // "" from the Plugins page, "rlv" from Restrictions, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llToLower(llDumpList2String(llDeleteSubList(words, 0, 0), " "));

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Proximity.", id
                );
            }
            else if (llListFindList(["off", "on", "mode", "range", "trust", "tell"], [command]) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, value))
            {
                send_message(id, "Proximity → " + llStringTrim(command + " " + value, STRING_TRIM));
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
