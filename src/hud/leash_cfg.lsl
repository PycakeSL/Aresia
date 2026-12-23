// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  leash_cfg.lsl
//
//  The leash's Configure menu, and the leash itself: the worn collar draws
//  the particles (collar.lsl), this script tells it how.
//
//    Turn       turns the wearer to the holder when they're pulled.
//    Ribbon     draws a flat ribbon.
//    No Escape  RLV keeps the wearer from flying or teleporting away.
//    Auto TP    the wearer follows the holder to other regions.
//    Color, Texture, Glow, Gravity, Burst, Scale  how it looks.
//    Reset      everything as it was at the start.
//
//  The leash goes to the holder's leash handle when they wear one that
//  works like OpenCollar's, else to the holder.
//
//  Textures are saved by UUID, so none has to be in the HUD.
//
//  Chat: leash configure | leash turn|noescape|autotp on|off
//
//  Saved in linkset data:
//    $particle_*        how the leash looks
//    $leash_turn, $leash_strict (No Escape), $leash_autotp, $leash_ribbon
//                       "1" or "0"
//    $leash_tex:<name>  a texture of the list, $leash_tex_seeded "1" = the
//                       first ones were added
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer HANDLE_CHANNEL        = -8888;  // OpenCollar's channel for leash handles
float   HANDLE_CHECK_INTERVAL = 4.0;    // seconds between questions to the holder's handle
integer HANDLE_TIMEOUT        = 12;     // seconds without an answer before the handle is dropped
float   MENU_TIMEOUT          = 120.0;  // seconds before a menu nobody uses closes
float   MAX_SCALE             = 4.0;
integer MAX_TEXTURES          = 30;

// Name and UUID. The first one is the default.
// These are OpenCollar's (CC BY-SA 4.0, see ATTRIBUTIONS)
list STARTER_TEXTURES = [
    "Chain", "4cde01ac-4279-2742-71e1-47ff81cc3529",
    "Silk", "cdb7025a-9283-17d9-8d20-cee010f36e90",
    "Leather", "8f4c3616-46a4-1ed6-37dc-9705b754b7f1",
    "Rope", "9a342cda-d62a-ae1f-fc32-a77a24a85d73"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer COLLAR_SYNC                  = 6000;       // a collar said hello: send it the leash again
integer CHAT_COMMAND                 = 7000;       // a chat command, id = who said it
integer MEMORY_REPORT                = 9990;       // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                   = 9991;       // settings.lsl says these to id
integer SAY_ERROR                    = 9993;
integer SAY_CHAT                     = 9995;
integer LEASH_CONFIG_REQUEST_UPDATE  = 251422;     // leash.lsl sends the leash's state again
integer LEASH_MENU                   = 23274274;   // opens the Leash menu
integer OPEN_CONFIG_MENU             = 52564632;   // opens this menu
integer LEASH_CONFIG_PARTICLE_UPDATE = 52564634;   // "0|target|is missing", or "" for no leash
integer COLLAR_CHANNEL               = -48120128;  // the worn collar, the same as in collar.lsl and main.lsl

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer CONFIG_STAGE_MAIN    = 0;
integer CONFIG_STAGE_TEXTURE = 1;
integer CONFIG_STAGE_TEXTBOX = 2;

// The number menus
integer CONFIG_STAGE_GRAVITY = 4;
integer CONFIG_STAGE_BURST   = 5;
integer CONFIG_STAGE_SCALE   = 6;
integer CONFIG_STAGE_COLOR   = 7;
integer CONFIG_STAGE_GLOW    = 8;

list g_page_1_buttons = [
    "Back", "--", "▶",
    "Turn", "Ribbon", "No Escape",
    "Auto TP", "Color", "Texture",
    "Reset", "--", "--"
];

list g_page_2_buttons = [
    "Back", "◀", "--",
    "Glow", "--", "--",
    "Gravity", "Burst", "Scale",
    "--", "--", "--"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// NUMBER MENUS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One entry for each number menu, starting with Gravity
list g_number_data_keys = [
    "$particle_gravity", "$particle_burst_rate", "$particle_scale", "$particle_color", "$particle_glow"
];
list g_number_steps = ["0.1,0.01,0.5", "0.05,0.1,0.5", "0.01,0.05,0.1", "1,10,100", "0.01,0.05,0.1,0.5"];
list g_chosen_steps = [0, 0, 0, 0, 0];  // which of those steps is used now

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The leash
key     g_leash_target = NULL_KEY;  // NULL_KEY = no leash
integer g_is_missing;               // the holder isn't in the region
string  g_last_sent;                // the last message to the worn collar

// The holder's leash handle
key     g_handle = NULL_KEY;  // NULL_KEY = they don't wear one
key     g_handle_point;       // the prim of it where the leash ends
integer g_handle_time_left;

// The menu
integer g_config_channel;            // the text box answers on the channel below it
integer g_config_listener;
integer g_config_stage;
integer g_config_page;               // 0 or 1
float   g_menu_close_time;
string  g_config_textbox_mode = "";  // the setting that is being typed
integer g_texture_page        = 0;
integer g_is_deleting_textures;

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

string format_float(string text)
{
    integer dot = llSubStringIndex(text, ".");

    if (dot == -1) return text + ".0";

    while (llGetSubString(text, -1, -1) == "0")
    {
        text = llDeleteSubString(text, -1, -1);
    }

    if (llGetSubString(text, -1, -1) == ".") text += "0";

    return text;
}

integer is_number(string text)
{
    integer digits = 0;
    integer dots = 0;
    integer is_valid = TRUE;
    integer i;

    for (i = 0; i < llStringLength(text); ++i)
    {
        string character = llGetSubString(text, i, i);
        if (llSubStringIndex("0123456789", character) != -1) ++digits;
        else if (character == ".") ++dots;
        else if (((character != "-") && (character != "+")) || (i != 0)) is_valid = FALSE;
    }

    return (is_valid && (digits > 0) && (dots < 2));
}

// With overwrite, a setting that is already there is replaced too.
set_default(string data_key, string value, integer overwrite)
{
    if (overwrite || llLinksetDataRead(data_key) == "") llLinksetDataWrite(data_key, value);
}

set_default_settings(integer overwrite)
{
    // The starter textures, the first time and with every Reset
    if (overwrite || llLinksetDataRead("$leash_tex_seeded") == "")
    {
        integer i;
        for (i = 0; i < llGetListLength(STARTER_TEXTURES); i += 2)
        {
            set_default(
                "$leash_tex:" + llList2String(STARTER_TEXTURES, i),
                llList2String(STARTER_TEXTURES, i + 1),
                FALSE
            );
        }

        llLinksetDataWrite("$leash_tex_seeded", "1");
    }

    set_default("$particle_texture", llList2String(STARTER_TEXTURES, 1), overwrite);
    set_default("$particle_texture_name", llList2String(STARTER_TEXTURES, 0), overwrite);
    set_default("$particle_color", (string)<1.0, 1.0, 1.0>, overwrite);
    set_default("$particle_scale", (string)<0.04, 0.04, 1.0>, overwrite);
    set_default("$particle_age", "3.5", overwrite);
    set_default("$particle_burst_rate", "0.0", overwrite);
    set_default("$particle_count", "1", overwrite);
    set_default("$particle_gravity", "-0.2", overwrite);
    set_default("$leash_strict", (string)TRUE, overwrite);
    set_default("$leash_turn", (string)FALSE, overwrite);
    set_default("$leash_autotp", (string)TRUE, overwrite);
    set_default("$leash_ribbon", (string)FALSE, overwrite);
    set_default("$particle_glow", "0.0", overwrite);
}

// The timer only runs with a leash or an open menu.
update_timer()
{
    if (g_leash_target != NULL_KEY || g_config_listener != 0) llSetTimerEvent(HANDLE_CHECK_INTERVAL);
    else llSetTimerEvent(0.0);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// No Escape and Auto TP hold the wearer, so only the holder or the same rank or higher can change them.
integer is_no_escape_locked(key id)
{
    string rank_text = llLinksetDataRead("$leash_rank");
    if (rank_text == "") return FALSE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (id == llGetOwner())
    {
        // The locked wearer can only change it on a leash they started themselves
        if (llLinksetDataRead("$lock_status") != "1" ||
            llSubStringIndex(users, "," + (string)id + ",2,") != -1)
        {
            return FALSE;
        }

        return ((llSubStringIndex(users, ",2,") != -1 ||
            (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
            llLinksetDataRead("$captured") != "") &&
            llLinksetDataRead("$leash_self") != "1");
    }

    if ((string)id == llLinksetDataRead("$leash_holder")) return FALSE;
    integer leash_rank = (integer)rank_text;
    integer own_rank = -1;
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) own_rank = 2;
    else if (llSubStringIndex(users, "," + (string)id + ",1,") != -1) own_rank = 1;
    if (own_rank >= leash_rank) return FALSE;
    if (leash_rank <= 0) return TRUE;

    return (llSubStringIndex(users, ",2,") != -1 ||
        (leash_rank == 1 && llSubStringIndex(users, ",1,") != -1));
}

// new_value: 1 = on, 0 = off, -1 = the other way. FALSE when it was refused.
integer change_flag(key id, integer flag, integer new_value)
{
    if (flag && is_no_escape_locked(id))
    {
        if (id == llGetOwner()) send_denied(id, "The collar is locked tight.");
        else send_denied(id, "Someone with a higher rank set this.");
        return FALSE;
    }

    string data_key = llList2String(["$leash_turn", "$leash_strict", "$leash_autotp"], flag);
    if (new_value < 0) new_value = !(integer)llLinksetDataRead(data_key);
    llLinksetDataWrite(data_key, (string)new_value);
    llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Tells the worn collar how to draw the leash.
draw_leash()
{
    string msg = "leash|";
    if (g_leash_target != NULL_KEY && !g_is_missing)
    {
        key draw_to = g_leash_target;
        if (g_handle != NULL_KEY) draw_to = g_handle_point;
        msg = llDumpList2String(
            [
                "leash", draw_to,
                (float)llLinksetDataRead("$particle_age"),
                (vector)llLinksetDataRead("$particle_color"),
                (vector)llLinksetDataRead("$particle_scale"),
                (float)llLinksetDataRead("$particle_burst_rate"),
                (integer)llLinksetDataRead("$particle_count"),
                (float)llLinksetDataRead("$particle_gravity"),
                llLinksetDataRead("$particle_texture"),
                (float)llLinksetDataRead("$particle_glow"),
                llLinksetDataRead("$leash_ribbon")
            ],
            "|"
        );
    }

    // Not from a new HUD that isn't set up yet
    if ((msg != g_last_sent) && ((llLinksetDataRead("$ho_done") == "1") || !llGetAttached()))
    {
        g_last_sent = msg;
        llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, msg);
    }
}

// The holder's leash handle says it's there, or that it's being taken off.
handle_leash_handle(key id, string msg)
{
    string info = llGetSubString(msg, 36, -1);
    if (id == g_handle && info == "handle detached")
    {
        g_handle = NULL_KEY;
        draw_leash();
        return;
    }

    key point = id;
    if (llSubStringIndex(info, "|LMV2|ReplyPoint|handle|") == 0) point = (key)llGetSubString(info, 24, 59);
    else if (info != "handle ok") return;
    else if (id == g_handle) point = g_handle_point;
    if (g_leash_target == NULL_KEY) return;

    if (llGetSubString(msg, 0, 35) != (string)g_leash_target || llGetOwnerKey(id) != g_leash_target)
    {
        return;
    }

    // Only a prim of the holder counts
    if (llGetOwnerKey(point) != g_leash_target) point = id;
    g_handle_time_left = HANDLE_TIMEOUT;

    if ((id != g_handle) || (point != g_handle_point))
    {
        g_handle = id;
        g_handle_point = point;
        draw_leash();
    }

    return;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_config_dialog(integer stage, key id)
{
    llListenRemove(g_config_listener);

    g_config_listener = llListen(g_config_channel, "", id, "");
    g_config_stage = stage;
    g_menu_close_time = llGetTime() + MENU_TIMEOUT;
    update_timer();

    list buttons = g_page_1_buttons;
    if (g_config_page) buttons = g_page_2_buttons;
    string footer = "Choose a particle setting.";
    if (stage == CONFIG_STAGE_TEXTURE)
    {
        // A page of the texture list
        footer = "Choose a texture.";

        if (g_is_deleting_textures)
        {
            footer = "Delete mode: choose a texture to delete it. Delete again to stop.";
        }

        integer total = llLinksetDataCountFound("^\\$leash_tex:");
        integer max_pages = (total + 4) / 5;
        if (max_pages == 0) max_pages = 1;
        if (g_texture_page >= max_pages) g_texture_page = max_pages - 1;
        if (g_texture_page < 0) g_texture_page = 0;

        list found = llLinksetDataFindKeys("^\\$leash_tex:", g_texture_page * 5, 5);
        integer found_count = llGetListLength(found);
        list names = [];
        integer i;

        for (i = 0; i < 5; ++i)
        {
            string name = "--";
            if (i < found_count) name = llDeleteSubString(llList2String(found, i), 0, 10);
            names += [name];
        }

        string previous_button = "--";
        string next_button = "--";
        if (g_texture_page > 0) previous_button = "◀";
        if (g_texture_page + 1 < max_pages) next_button = "▶";

        buttons = ["Back", previous_button, next_button] + llList2List(names, 2, 4) + ["Custom"] +
            llList2List(names, 0, 1) + ["Delete", "--", "--"];
    }
    else if (stage >= CONFIG_STAGE_GRAVITY)
    {
        footer = "Choose a number.";
        integer menu_index = stage - CONFIG_STAGE_GRAVITY;
        string step = llList2String(
            llCSV2List(llList2String(g_number_steps, menu_index)), llList2Integer(g_chosen_steps, menu_index)
        );

        if (stage == CONFIG_STAGE_COLOR)
        {
            vector color = (vector)llLinksetDataRead("$particle_color");
            buttons = [
                "Back", step, "Custom",
                " ▼", "▼", "▼ ",
                " " + (string)llRound(color.x * 255.0) + " ", " " + (string)llRound(color.y * 255.0) + " ", " " + (string)llRound(color.z * 255.0) + " ",
                " ▲", "▲", "▲ "
            ];
        }
        else
        {
            string value = llLinksetDataRead(llList2String(g_number_data_keys, menu_index));
            if (stage == CONFIG_STAGE_SCALE)
            {
                vector scale = (vector)value;
                value = (string)scale.x;
            }

            buttons = [
                "Back", format_float((string)((float)step)), "Custom",
                "--", "▼", "--",
                "--", " " + format_float(value) + " ", "--",
                "--", "▲", "--"
            ];
        }
    }

    // Only the settings of this page, or the text gets too long
    string lines;
    if (g_config_page)
    {
        vector scale = (vector)llLinksetDataRead("$particle_scale");
        lines = "  ↳ Scale → " + format_float((string)scale.x) + "\n" +
            "  ↳ Burst → " + format_float(llLinksetDataRead("$particle_burst_rate")) + "\n" +
            "  ↳ Gravity → " + format_float(llLinksetDataRead("$particle_gravity")) + "\n" +
            "  ↳ Glow → " + format_float(llLinksetDataRead("$particle_glow")) + "\n";
    }
    else
    {
        vector color = (vector)llLinksetDataRead("$particle_color");
        string texture = llLinksetDataRead("$particle_texture_name");

        integer turn = ((integer)llLinksetDataRead("$leash_turn") != 0);
        integer no_escape = ((integer)llLinksetDataRead("$leash_strict") != 0);
        integer ribbon = ((integer)llLinksetDataRead("$leash_ribbon") != 0);
        integer auto_tp = (llLinksetDataRead("$leash_autotp") != "0");

        lines = "  ↳ Texture → " + texture + "\n" +
            "  ↳ Color → " + (string)llRound(color.x * 255) + " " + (string)llRound(color.y * 255) + " " +
            (string)llRound(color.z * 255) + "\n" +
            "  ↳ Turn → " + llGetSubString("✕✔", turn, turn) + "\n" +
            "  ↳ No Escape → " + llGetSubString("✕✔", no_escape, no_escape) + "\n" +
            "  ↳ Ribbon Mask → " + llGetSubString("✕✔", ribbon, ribbon) + "\n" +
            "  ↳ Auto TP → " + llGetSubString("✕✔", auto_tp, auto_tp) + "\n";
    }

    llDialog(
        id,
        "\n" +
            "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n" +
            "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
            "▸ Config\n\n" +
            "▸ Settings:\n" +
            lines +
            "\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n" +
            footer,
        buttons,
        g_config_channel
    );
}

open_config_textbox(key id, string setting_name, string example)
{
    g_config_stage = CONFIG_STAGE_TEXTBOX;
    llListenRemove(g_config_listener);
    g_config_listener = llListen(g_config_channel - 1, "", id, "");
    string current;
    if (g_config_textbox_mode == "$particle_color")
    {
        vector color = (vector)llLinksetDataRead("$particle_color");
        current = (string)llRound(color.x * 255.0) + " " + (string)llRound(color.y * 255.0) + " " +
            (string)llRound(color.z * 255.0);
    }
    else if (g_config_textbox_mode == "$particle_scale")
    {
        vector scale = (vector)llLinksetDataRead("$particle_scale");
        current = format_float((string)scale.x);
    }
    else if (g_config_textbox_mode == "$particle_texture")
    {
        current = llLinksetDataRead("$particle_texture_name");
    }
    else
    {
        current = format_float(llLinksetDataRead(g_config_textbox_mode));
    }

    llTextBox(
        id,
        "\n" +
            "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n" +
            "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
            "▸ Config\n\n" +
            "▸ Current " + setting_name + " → " + current + "\n\n" +
            "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n" +
            "Example: " + example,
        g_config_channel - 1
    );
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_main_menu(key id, string msg)
{
    if (msg == "Back")
    {
        llMessageLinked(LINK_THIS, LEASH_MENU, "", id);
        return;
    }

    // The number menus
    integer number_menu = llListFindList(["Gravity", "Burst", "Scale", "Color", "Glow"], [msg]);
    if (number_menu != -1)
    {
        open_config_dialog(CONFIG_STAGE_GRAVITY + number_menu, id);
        return;
    }

    if (msg == "Texture")
    {
        g_texture_page = 0;
        g_is_deleting_textures = FALSE;
        open_config_dialog(CONFIG_STAGE_TEXTURE, id);
        return;
    }

    integer flag = llListFindList(["Turn", "No Escape", "Auto TP"], [msg]);
    if (msg == "▶" || msg == "◀")
    {
        g_config_page = (msg == "▶");
    }
    else if (flag != -1)
    {
        change_flag(id, flag, -1);
    }
    else if (msg == "Ribbon")
    {
        llLinksetDataWrite("$leash_ribbon", (string)(!(integer)llLinksetDataRead("$leash_ribbon")));
        llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
    }
    else if (msg == "Reset")
    {
        // Without the right to change No Escape and Auto TP, those two stay
        string old_no_escape = llLinksetDataRead("$leash_strict");
        string old_auto_tp = llLinksetDataRead("$leash_autotp");
        set_default_settings(TRUE);

        if (is_no_escape_locked(id))
        {
            llLinksetDataWrite("$leash_strict", old_no_escape);
            llLinksetDataWrite("$leash_autotp", old_auto_tp);
        }

        llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
    }

    open_config_dialog(CONFIG_STAGE_MAIN, id);

    return;
}

handle_textbox_input(key id, string msg)
{
    integer returning_stage = CONFIG_STAGE_MAIN;
    if (g_config_textbox_mode != "")
    {
        string clean_msg = llStringTrim(msg, STRING_TRIM);

        if (g_config_textbox_mode == "$particle_color")
        {
            returning_stage = CONFIG_STAGE_COLOR;

            // "#ffffff", "255 255 255" or "<1.0, 1.0, 1.0>"
            vector color = <-1.0, -1.0, -1.0>;
            integer length = llStringLength(clean_msg);
            if (length == 6 || (length == 7 && llGetSubString(clean_msg, 0, 0) == "#"))
            {
                string hex = clean_msg;
                if (llGetSubString(hex, 0, 0) == "#") hex = llDeleteSubString(hex, 0, 0);
                integer is_valid = (llStringLength(hex) == 6);
                integer i;
                for (i = 0; i < llStringLength(hex); ++i)
                {
                    if (llSubStringIndex("0123456789abcdef", llToLower(llGetSubString(hex, i, i))) == -1)
                    {
                        is_valid = FALSE;
                    }
                }

                if (is_valid)
                {
                    color = <(integer)(
                        "0x" + llGetSubString(hex, 0, 1)
                    ) / 255.0, (integer)("0x" + llGetSubString(hex, 2, 3)) / 255.0, (integer)("0x" + llGetSubString(hex, 4, 5)) / 255.0 > ;
                }
            }
            else
            {
                list parts = llParseString2List(
                    llDumpList2String(llParseString2List(clean_msg, ["<", ">", ","], []), " "), [" "], []
                );
                if ((llGetListLength(parts) == 3) &&
                    is_number(llList2String(parts, 0)) &&
                    is_number(llList2String(parts, 1)) &&
                    is_number(llList2String(parts, 2)))
                {
                    color = <(float)llList2String(
                        parts, 0
                    ), (float)llList2String(parts, 1), (float)llList2String(parts, 2) > ;
                    if (color.x > 1.0 || color.y > 1.0 || color.z > 1.0) color = color / 255.0;
                }
            }

            if (color.x >= 0.0)
            {
                if (color.x > 1.0) color.x = 1.0;
                if (color.y > 1.0) color.y = 1.0;
                if (color.z > 1.0) color.z = 1.0;
                if (color.y < 0.0) color.y = 0.0;
                if (color.z < 0.0) color.z = 0.0;
                llLinksetDataWrite("$particle_color", (string)color);
            }
            else
            {
                send_error(id, "That isn't a valid color.");
            }
        }
        else if (g_config_textbox_mode == "$particle_texture")
        {
            // "<uuid> [name]". The name has to fit on a button
            returning_stage = CONFIG_STAGE_TEXTURE;
            list words = llParseString2List(clean_msg, [" "], []);
            string texture = llList2String(words, 0);
            string texture_name = llGetSubString(llDumpList2String(llDeleteSubList(words, 0, 0), " "), 0, 11);

            if (texture_name == "") texture_name = llGetSubString(texture, 0, 7);

            while (llStringLength(llStringToBase64(texture_name)) > 32)
            {
                texture_name = llDeleteSubString(texture_name, -1, -1);
            }

            integer is_uuid = FALSE;
            if ((key)texture) is_uuid = TRUE;

            if (!is_uuid)
            {
                send_error(id, "That isn't a valid UUID.");
            }
            else if (llListFindList(["Back", "◀", "▶", "--", "Delete", "Custom"], [texture_name]) != -1)
            {
                send_error(id, "A button already has that name. Pick another.");
            }
            else if (llLinksetDataRead("$leash_tex:" + texture_name) == "" &&
                llLinksetDataCountFound("^\\$leash_tex:") >= MAX_TEXTURES)
            {
                send_error(id, "The texture list is full. Delete one first.");
            }
            else
            {
                llLinksetDataWrite("$leash_tex:" + texture_name, texture);
                llLinksetDataWrite("$particle_texture", texture);
                llLinksetDataWrite("$particle_texture_name", texture_name);
            }
        }
        else
        {
            // A number for Gravity, Burst, Scale or Glow
            integer menu_index = llListFindList(g_number_data_keys, [g_config_textbox_mode]);
            if (menu_index != -1) returning_stage = CONFIG_STAGE_GRAVITY + menu_index;

            // Scale can be a vector too: its first number counts
            if (returning_stage == CONFIG_STAGE_SCALE)
            {
                clean_msg = llList2String(
                    llParseString2List(
                        llDumpList2String(llParseString2List(clean_msg, ["<", ">", ","], []), " "), [" "], []
                    ),
                    0
                );
            }

            if (!is_number(clean_msg))
            {
                send_error(id, "That isn't a number.");
            }
            else
            {
                float number = (float)clean_msg;
                if (returning_stage == CONFIG_STAGE_SCALE)
                {
                    if (number < 0.005) number = 0.005;
                    else if (number > MAX_SCALE) number = MAX_SCALE;
                    llLinksetDataWrite("$particle_scale", (string)<number, number, 1.0>);
                }
                else
                {
                    if (returning_stage == CONFIG_STAGE_BURST && number < 0.0) number = 0.0;

                    if (returning_stage == CONFIG_STAGE_GLOW)
                    {
                        if (number < 0.0) number = 0.0;
                        else if (number > 1.0) number = 1.0;
                    }

                    llLinksetDataWrite(g_config_textbox_mode, (string)number);
                }
            }
        }
    }

    g_config_textbox_mode = "";
    llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
    open_config_dialog(returning_stage, id);

    return;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_config_channel = -1 - (integer)llFrand(2000000000.0);
        llListen(HANDLE_CHANNEL, "", NULL_KEY, "");

        // Older versions saved the name of a texture in the HUD: back to the default
        string texture = llLinksetDataRead("$particle_texture");
        if ((key)texture)
        {
            if (llLinksetDataRead("$particle_texture_name") == "")
            {
                llLinksetDataWrite("$particle_texture_name", "Custom");
                llLinksetDataWrite("$leash_tex:Custom", texture);
            }
        }
        else
        {
            llLinksetDataDelete("$particle_texture");
        }

        set_default_settings(FALSE);

        // leash.lsl sends the leash again, so it's drawn after a reset
        llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == OPEN_CONFIG_MENU || (num == CHAT_COMMAND && llToLower(str) == "leash configure"))
        {
            g_config_page = 0;
            open_config_dialog(CONFIG_STAGE_MAIN, id);
        }
        else if (num == CHAT_COMMAND)
        {
            // "strict" is an older name of No Escape
            list words = llParseString2List(llToLower(str), [" "], []);
            integer flag = llListFindList(
                ["turn", "noescape", "autotp", "strict"], [llList2String(words, 1)]
            );
            if (flag == 3) flag = 1;
            string value = llList2String(words, 2);
            if (llList2String(words, 0) == "leash" && flag != -1 && (value == "on" || value == "off"))
            {
                if (change_flag(id, flag, value == "on"))
                {
                    send_message(id, llList2String(["Turn", "No Escape", "Auto TP"], flag) + " → " + value);
                }
            }
        }
        else if (num == LEASH_CONFIG_PARTICLE_UPDATE)
        {
            list parts = llParseString2List(str, ["|"], []);
            key target = NULL_KEY;
            if (str != "") target = llList2Key(parts, 1);
            g_is_missing = llList2Integer(parts, 2);

            if (target != g_leash_target)
            {
                g_leash_target = target;
                g_handle = NULL_KEY;

                // See if the new holder wears a leash handle
                if (g_leash_target != NULL_KEY && !g_is_missing)
                {
                    llRegionSayTo(g_leash_target, HANDLE_CHANNEL, (string)g_leash_target + "handle");
                }
            }

            draw_leash();
            update_timer();
        }
        else if (num == COLLAR_SYNC)
        {
            g_last_sent = "";
            draw_leash();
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

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == HANDLE_CHANNEL)
        {
            handle_leash_handle(id, msg);
            return;
        }

        if (channel != g_config_channel && channel != g_config_channel - 1) return;

        // A text box answers on its own channel, so an old dialog isn't read as a value
        if ((channel == g_config_channel - 1) != (g_config_stage == CONFIG_STAGE_TEXTBOX)) return;

        // Their access can change while the menu is open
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

        if (!has_access)
        {
            send_denied(id, "You don't have access to this collar.");
            llListenRemove(g_config_listener);
            g_config_listener = 0;
            g_config_textbox_mode = "";
            update_timer();
            return;
        }

        g_menu_close_time = llGetTime() + MENU_TIMEOUT;

        // Custom sets these, and the text box opens at the end
        string setting_name;
        string example;
        integer stage = g_config_stage;

        if (stage == CONFIG_STAGE_MAIN)
        {
            handle_main_menu(id, msg);
            return;
        }
        else if (stage == CONFIG_STAGE_TEXTURE)
        {
            // The list is for everyone, so not everyone can change it
            integer can_edit_list = (id == llGetOwner() ||
                llSubStringIndex(users, id_entry + "2,") != -1 ||
                llSubStringIndex(users, id_entry + "1,") != -1);
            string uuid = llLinksetDataRead("$leash_tex:" + msg);

            if (msg == "Back" && !g_is_deleting_textures)
            {
                open_config_dialog(CONFIG_STAGE_MAIN, id);
                return;
            }

            if (msg == "Back")
            {
                g_is_deleting_textures = FALSE;
            }
            else if (msg == "◀")
            {
                --g_texture_page;
            }
            else if (msg == "▶")
            {
                ++g_texture_page;
            }
            else if ((msg == "Delete" || msg == "Custom" || g_is_deleting_textures) && !can_edit_list)
            {
                send_denied(id, "Only owners, trust and the wearer can add or delete textures.");
                g_is_deleting_textures = FALSE;
            }
            else if (msg == "Delete")
            {
                g_is_deleting_textures = !g_is_deleting_textures;
            }
            else if (msg == "Custom")
            {
                g_is_deleting_textures = FALSE;
                g_config_textbox_mode = "$particle_texture";
                setting_name = "Texture";
                example = "\n  4cde01ac-4279-2742-71e1-47ff81cc3529 Chain\nThe UUID, then a name for the button (optional, up to 12 letters).";
            }
            else if (uuid != "" && g_is_deleting_textures)
            {
                // The one in use was deleted: back to the default
                llLinksetDataDelete("$leash_tex:" + msg);

                if (msg == llLinksetDataRead("$particle_texture_name"))
                {
                    llLinksetDataWrite("$particle_texture", llList2String(STARTER_TEXTURES, 1));
                    llLinksetDataWrite("$particle_texture_name", llList2String(STARTER_TEXTURES, 0));
                    llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
                }
            }
            else if (uuid != "")
            {
                llLinksetDataWrite("$particle_texture", uuid);
                llLinksetDataWrite("$particle_texture_name", msg);
                llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
                open_config_dialog(CONFIG_STAGE_MAIN, id);
                return;
            }

            // Something else: show the list again
            if (setting_name == "")
            {
                open_config_dialog(CONFIG_STAGE_TEXTURE, id);
                return;
            }
        }
        else if (stage == CONFIG_STAGE_TEXTBOX)
        {
            handle_textbox_input(id, msg);
            return;
        }
        else if (stage >= CONFIG_STAGE_GRAVITY)
        {
            // The number menus
            if (msg == "Back")
            {
                open_config_dialog(CONFIG_STAGE_MAIN, id);
                return;
            }

            if (msg == "--")
            {
                open_config_dialog(stage, id);
                return;
            }

            integer menu_index = stage - CONFIG_STAGE_GRAVITY;
            list steps = llCSV2List(llList2String(g_number_steps, menu_index));
            integer step_index = llList2Integer(g_chosen_steps, menu_index);
            string step_text = llList2String(steps, step_index);
            string step_button = step_text;

            if (stage != CONFIG_STAGE_COLOR) step_button = format_float((string)((float)step_text));

            if (msg == step_button)
            {
                // The step button changes the step size
                ++step_index;
                if (step_index >= llGetListLength(steps)) step_index = 0;
                g_chosen_steps = llListReplaceList(g_chosen_steps, [step_index], menu_index, menu_index);
                open_config_dialog(stage, id);
                return;
            }

            string data_key = llList2String(g_number_data_keys, menu_index);
            if (msg == "Custom")
            {
                g_config_textbox_mode = data_key;
                setting_name = llList2String(["Gravity", "Burst", "Scale", "Color", "Glow"], menu_index);
                example = llList2String(
                    [
                        "\n  -0.2", "\n  0.1", "\n  0.04",
                        "\n  #ffffff \n  255 255 255 \n  <1.0,1.0,1.0>\nRead as LSL format if every value is below 1.0.",
                        "\n  0.1"
                    ],
                    menu_index
                );
            }
            else if (stage == CONFIG_STAGE_COLOR)
            {
                integer color_step = (integer)step_text;
                vector color = (vector)llLinksetDataRead("$particle_color");

                integer red = llRound(color.x * 255.0);
                integer green = llRound(color.y * 255.0);
                integer blue = llRound(color.z * 255.0);

                // The spaces in the labels tell red, green and blue apart
                if (msg == " ▲") red = red + color_step;
                else if (msg == " ▼") red = red - color_step;

                if (msg == "▲") green = green + color_step;
                else if (msg == "▼") green = green - color_step;

                if (msg == "▲ ") blue = blue + color_step;
                else if (msg == "▼ ") blue = blue - color_step;

                if (red > 255) red = 255;
                else if (red < 0) red = 0;
                if (green > 255) green = 255;
                else if (green < 0) green = 0;
                if (blue > 255) blue = 255;
                else if (blue < 0) blue = 0;

                llLinksetDataWrite("$particle_color", (string)<red / 255.0, green / 255.0, blue / 255.0>);
                llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
                open_config_dialog(CONFIG_STAGE_COLOR, id);
                return;
            }
            else
            {
                float step = (float)step_text;
                float new_number;

                if (stage == CONFIG_STAGE_SCALE)
                {
                    vector scale = (vector)llLinksetDataRead(data_key);
                    new_number = scale.x;
                }
                else
                {
                    new_number = (float)llLinksetDataRead(data_key);
                }

                if (msg == "▲") new_number = new_number + step;
                else if (msg == "▼") new_number = new_number - step;

                if (stage == CONFIG_STAGE_SCALE)
                {
                    if (new_number < 0.005) new_number = 0.005;
                    else if (new_number > MAX_SCALE) new_number = MAX_SCALE;
                    llLinksetDataWrite(data_key, (string)<new_number, new_number, 1.0>);
                }
                else
                {
                    if (stage == CONFIG_STAGE_GLOW)
                    {
                        if (new_number > 1.0) new_number = 1.0;
                        else if (new_number < 0.0) new_number = 0.0;
                    }
                    else if (stage == CONFIG_STAGE_BURST)
                    {
                        if (new_number < 0.0) new_number = 0.0;
                    }

                    llLinksetDataWrite(data_key, (string)new_number);
                }

                llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", "");
                open_config_dialog(stage, id);
                return;
            }
        }

        // Custom was pressed
        if (setting_name != "") open_config_textbox(id, setting_name, example);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with the first textures
            llLinksetDataDeleteFound("^\\$(leash_tex|particle_texture)", "");
            llResetScript();
        }
    }

    timer()
    {
        // Ask the holder's handle if it's still there
        if (g_leash_target != NULL_KEY && !g_is_missing)
        {
            llRegionSayTo(g_leash_target, HANDLE_CHANNEL, (string)g_leash_target + "handle");
        }

        if (g_handle != NULL_KEY)
        {
            g_handle_time_left -= (integer)HANDLE_CHECK_INTERVAL;
            if (g_handle_time_left <= 0)
            {
                g_handle = NULL_KEY;
                draw_leash();
            }
        }

        // Nobody uses the menu any more
        if (g_config_listener != 0 && llGetTime() > g_menu_close_time)
        {
            llListenRemove(g_config_listener);
            g_config_listener = 0;
        }

        update_timer();
    }
}
