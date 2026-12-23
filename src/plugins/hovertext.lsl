// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  hovertext.lsl   (in-world name: "*hovertext")
//
//  Floating text over the worn collar: one text and its color.
//
//  The text shows on the collar's prim with $hovertext in its description,
//  or on the collar itself. collar.lsl does that part: this script only
//  sends it what to show.
//
//  Chat: hovertext on | off | text <words> | color <name, #hex or r g b>
//
//  Saved in linkset data:
//    $hovertext       on|color|set by rank
//    $hovertext_text  the text
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME      = "Hovertext";  // the button on the Plugins page
integer HOVERTEXT_LINK   = 9000;         // this plugin's link number
string  DEFAULT_SETTINGS = "0|White|0";  // same order as $hovertext above
integer MAX_TEXT_BYTES   = 200;          // a prim holds 254, the collar's empty lines take some
float   MOVE_STEP        = 0.02;         // metres the text moves with ▲ and ▼
string  HELP_NOTECARD    = "~Hovertext_Help";

// The Color page, 9 at most. One capital letter, the rest small
list COLORS = [
    "White", <1.0, 1.0, 1.0>, "Red", <1.0, 0.15, 0.15>, "Pink", <1.0, 0.3, 0.7>,
    "Purple", <0.65, 0.3, 1.0>, "Blue", <0.3, 0.5, 1.0>, "Cyan", <0.25, 0.9, 1.0>,
    "Green", <0.3, 0.9, 0.35>, "Gold", <1.0, 0.8, 0.15>, "Orange", <1.0, 0.5, 0.1>
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES AND CHANNELS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer COLLAR_CHANNEL = -48120128;  // the worn collar listens here (same number in main.lsl and collar.lsl)
integer COLLAR_SYNC    = 6000;       // a collar was put on: send the text again
integer CHAT_COMMAND   = 7000;       // "plugins" opens the Plugins page
integer MEMORY_REPORT  = 9990;       // bytes to keep free, or "" to say the memory use
integer SAY_DENIED     = 9991;       // settings.lsl says these to id
integer SAY_ERROR      = 9993;
integer SAY_CHAT       = 9995;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$hovertext";
string DATA_TEXT     = "$hovertext_text";

integer SETTING_ENABLED = 0;
integer SETTING_COLOR   = 1;
integer SETTING_SET_BY  = 2;  // "2" = an owner, "0" = the wearer

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_MAIN  = 0;
integer STAGE_COLOR = 1;

integer TEXT_BOX_NONE  = 0;
integer TEXT_BOX_TEXT  = 1;
integer TEXT_BOX_COLOR = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // text boxes answer on the channel below it
integer g_menu_listener;
integer g_menu_stage;
integer g_open_text_box;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// Not before a new HUD has taken over from the old one.
send_to_collar(string msg)
{
    if (llGetAttached() && (llLinksetDataRead("$ho_done") != "1")) return;
    llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, msg);
}

// Cuts the end off a text that is longer than max_bytes.
string fit_bytes(string text, integer max_bytes)
{
    string encoded = llStringToBase64(text);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > max_bytes)
    {
        text = llDeleteSubString(text, -1, -1);
        encoded = llStringToBase64(text);
    }

    return text;
}

// Takes a name from COLORS, "#ff50b4", "255 80 180" or "1.0 0.3 0.7".
// x is below 0 when it isn't a color.
vector parse_color(string text)
{
    integer index = llListFindList(COLORS, [text]);
    if (index != -1) return llList2Vector(COLORS, index + 1);
    vector color = <-1.0, 0.0, 0.0>;
    for (index = 0; index < llStringLength(text); ++index)
    {
        if (llSubStringIndex("0123456789abcdef#<>,. ", llGetSubString(text, index, index)) == -1)
        {
            return color;
        }
    }

    list parts = llParseString2List(text, [" ", ",", "<", ">", "#"], []);
    if (llGetListLength(parts) == 3)
    {
        color = <(float)llList2String(
            parts, 0
        ), (float)llList2String(parts, 1), (float)llList2String(parts, 2) > ;
        if ((color.x > 1.0) || (color.y > 1.0) || (color.z > 1.0)) color = color / 255.0;
    }
    else if ((llGetListLength(parts) == 1) && (llStringLength(llList2String(parts, 0)) == 6))
    {
        index = (integer)("0x" + llList2String(parts, 0));
        color = <(float)(index / 65536), (float)(index / 256 % 256), (float)(index % 256)>;
        color = color / 255.0;
    }

    return color;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS AND ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One part of $hovertext.
string get_setting(integer index)
{
    list settings = llParseStringKeepNulls(llLinksetDataRead(DATA_SETTINGS), ["|"], []);
    if (llGetListLength(settings) != 3) settings = llParseString2List(DEFAULT_SETTINGS, ["|"], []);

    return llList2String(settings, index);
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

// Shows the text on the collar, or takes it away.
update_collar_text()
{
    string msg = "text|";
    if (get_setting(SETTING_ENABLED) == "1")
    {
        msg += (string)parse_color(get_setting(SETTING_COLOR)) + "|" + llLinksetDataRead(DATA_TEXT);
    }

    send_to_collar(msg);
}

// Used by the buttons and the chat commands. FALSE when it was refused or not understood.
integer change_setting(key id, string setting, string value)
{
    if (!can_change_settings(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Hovertext.", id);
        return FALSE;
    }

    string error_text = "";
    string enabled = get_setting(SETTING_ENABLED);
    string color_name = get_setting(SETTING_COLOR);

    value = llStringTrim(value, STRING_TRIM);

    if (setting == "text")
    {
        // A typed "\n" is a new line. The viewer drops empty lines, so they get a space
        value = llReplaceSubString(value, "\\n", "\n", 0);
        value = llReplaceSubString(value, "\n\n", "\n \n", 0);
        value = llReplaceSubString(value, "\n\n", "\n \n", 0);
        if (llGetSubString(value, -1, -1) == "\n") value += " ";
        string full_text = value;
        value = fit_bytes(value, MAX_TEXT_BYTES);
        if (value != full_text) send_message(id, "That text is too long, so its end was cut off.");

        if (value == "")
        {
            error_text = "Say the text too, like: hovertext text Good Girl";
        }
        else
        {
            llLinksetDataWrite(DATA_TEXT, value);
            enabled = "1";
        }
    }
    else if (setting == "color")
    {
        // COLORS writes its names like "Pink"
        color_name = llToUpper(llGetSubString(value, 0, 0)) + llToLower(llDeleteSubString(value, 0, 0));
        if (llListFindList(COLORS, [color_name]) == -1) color_name = llToLower(value);
        vector color = parse_color(color_name);
        if (color.x < 0.0)
        {
            error_text = "Say a color's name (see the Color menu), #ff50b4, or 255 80 180.";
        }
    }
    else if (setting == "off")
    {
        enabled = "0";
    }
    else if (llLinksetDataRead(DATA_TEXT) == "")
    {
        error_text = "There's no text yet. Set one with Text.";
    }
    else
    {
        enabled = "1";
    }

    if (error_text != "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, error_text, id);
        return FALSE;
    }

    // Remember who set it up: an owner or the wearer
    llLinksetDataWrite(DATA_SETTINGS, enabled + "|" + color_name + "|" + (string)(2 * (id != llGetOwner())));
    update_collar_text();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_open_text_box = TEXT_BOX_NONE;
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer = "Choose what to change.";
    list buttons;

    if (g_menu_stage == STAGE_MAIN)
    {
        string text = llLinksetDataRead(DATA_TEXT);
        if (text == "") text = "No text yet.";
        description += "Plugins → Hovertext\n\n▸ Status → " +
            llList2String(["Off", "On"], get_setting(SETTING_ENABLED) == "1") +
            "\n  ↳ Color → " + get_setting(SETTING_COLOR) + "\n\n" + text;
        buttons = [
            "Back", "--", "Help",
            "--", "▼", "--",
            "--", "▲", "--",
            "Text", "Color", llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1")
        ];

        if (!can_change_settings(id))
        {
            buttons = [
                "Back", "--", "Help",
                "--", "--", "--",
                "--", "--", "--",
                "--", "--", "--"
            ];
            footer = "Only an owner can change it.";
        }
    }
    else
    {
        list color_names = llList2ListStrided(COLORS, 0, -1, 2);
        description += "Hovertext → Color\n\n  ↳ Color → " + get_setting(SETTING_COLOR);
        buttons = ["Back", "--", "Custom"] + llList2List(color_names, 6, 8) +
            llList2List(color_names, 3, 5) + llList2List(color_names, 0, 2);
        footer = "Choose a color. Custom: type your own.";
    }

    footer = "\n\n" + DIVIDER + "\n" + footer;

    // A dialog holds less than 512 bytes
    llDialog(
        id,
        fit_bytes(description, 508 - llStringLength(llStringToBase64(footer)) / 4 * 3) + footer,
        buttons,
        g_menu_channel
    );
}

open_text_box(key id, integer text_box, string title, string question)
{
    g_open_text_box = text_box;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
    llTextBox(
        id,
        "\n" + DIVIDER + "\n\n▸ Hovertext → " + title + "\n\n" + DIVIDER + "\n" + question,
        g_menu_channel - 1
    );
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)HOVERTEXT_LINK);
        update_collar_text();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with it off
            llLinksetDataDelete(DATA_SETTINGS);
            llLinksetDataDelete(DATA_TEXT);
            llResetScript();
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        // Only a text box's answer while one is open, only buttons otherwise
        if ((channel == g_menu_channel - 1) != (g_open_text_box != TEXT_BOX_NONE)) return;

        if (!get_access_level(id))
        {
            llMessageLinked(
                LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see the Hovertext.", id
            );
            return;
        }

        if (g_open_text_box != TEXT_BOX_NONE)
        {
            if (llStringTrim(msg, STRING_TRIM) != "")
            {
                change_setting(id, llList2String(["text", "color"], g_open_text_box - 1), msg);
            }
        }
        else if (msg == "Back")
        {
            if (g_menu_stage == STAGE_MAIN)
            {
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
                return;
            }

            g_menu_stage = STAGE_MAIN;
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
        else if (msg == "--")
        {
        }
        else if (!can_change_settings(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Hovertext.", id);
        }
        else if (g_menu_stage != STAGE_MAIN)
        {
            if (msg == "Custom")
            {
                open_text_box(
                    id, TEXT_BOX_COLOR, "Color → Custom", "Type a color, like #ff50b4 or 255 80 180."
                );
                return;
            }

            change_setting(id, "color", msg);
        }
        else if (msg == "▲")
        {
            send_to_collar("lift|" + (string)MOVE_STEP + "|" + (string)id);
        }
        else if (msg == "▼")
        {
            send_to_collar("lift|" + (string)(-MOVE_STEP) + "|" + (string)id);
        }
        else if (msg == "Color")
        {
            g_menu_stage = STAGE_COLOR;
        }
        else if (msg == "Disable")
        {
            change_setting(id, "off", "");
        }
        else if ((msg == "Text") || (llLinksetDataRead(DATA_TEXT) == ""))
        {
            open_text_box(id, TEXT_BOX_TEXT, "Text", "Type the text. Use \\n for a new line.");
            return;
        }
        else
        {
            change_setting(id, "on", "");
        }

        open_dialog(id);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == HOVERTEXT_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llDumpList2String(llDeleteSubList(words, 0, 0), " ");

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see the Hovertext.", id
                );
            }
            else if (llListFindList(["on", "off", "text", "color"], [command]) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, value))
            {
                send_message(id, "Hovertext → " + llStringTrim(command + " " + value, STRING_TRIM));
            }
        }
        else if (num == COLLAR_SYNC)
        {
            update_collar_text();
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
