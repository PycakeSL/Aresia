// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  anim.lsl
//
//  The Animations menu.
//
//    Pose       plays one pose. ▼ and ▲ change its height (RLV), and every
//               pose remembers its own.
//    Layers     animations that play on top of everything, as many as you
//               like. Their names start with "+".
//    Park       makes the wearer sit on the ground and stay there (RLV).
//               Only the same rank or higher can unpark them.
//    Pose Lock  the wearer, and anyone of a lower rank, can't change poses.
//    Height     Stand Height: a height for when no pose plays.
//
//  Put the animations in the HUD. Names starting with "~" aren't shown.
//
//  Chat: animations | pose [name] | layers | stop | park | unpark
//        poselock on|off | up [steps] | down [steps]
//
//  Based on OpenCollar's Animations menu (AnimLock, StandOffset, Posture, Park).
//
//  Saved in linkset data:
//    $anim_pose       the pose that plays
//    $anim_h:<pose>   that pose's height
//    $anim_l:<name>   a layer that's on
//    $anim_stand      "1" = Stand Height is on, $anim_stand_h = the height
//    $anim_lock       "1" = Pose Lock is on, $rank:pose = the rank who set it
//    $anim_park       the rank who parked them, $anim_park_self "1" = the wearer
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ANIMATIONS_PER_PAGE = 6;     // 6 at most, one number button each
integer MAX_NAME_LENGTH     = 13;    // longer names are cut, or the dialog gets too long
float   HEIGHT_STEP         = 0.02;  // metres per press on ▼ or ▲
float   HEIGHT_LIMIT        = 1.0;   // metres up or down
string  HIDDEN_PREFIX       = "~";   // names starting with this aren't shown (don't leave it empty)
string  LAYER_PREFIX        = "+";   // names starting with this are Layers (don't leave it empty)
float   REPARK_DELAY        = 2.0;   // seconds after a teleport before a parked wearer sits down again
string  HELP_NOTECARD       = "~Animations_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU          = 1000;      // opens the main menu
integer ANIM_MENU                 = 4000;      // opens this menu
integer ANIM_UNPARK               = 4001;      // unparks. "sit|..." = they're being sat somewhere else, see RLV_FORCE
integer CHAT_COMMAND              = 7000;      // a chat command, id = who said it
integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank|p"
integer RLV_CHECKED               = 3004;      // the RLV check is done, "1" = RLV was found
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_MAIN   = 0;
integer STAGE_POSE   = 1;
integer STAGE_LAYERS = 2;  // has to be STAGE_POSE + 1

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;

// The list that is open
integer g_first_shown;  // the number of its first animation on this page
integer g_animation_count;
list    g_shown_animations;

// The pose
string g_playing_pose;  // "" = none
string g_pending_pose;  // waits for the permission to animate
float  g_sent_height;   // the last height sent to RLV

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

string shorten_text(string text, integer max_length)
{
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

// Two decimals, like "0.04" or "-0.10".
string format_height(float height)
{
    integer cents = llRound(height * 100.0);
    string sign = "";

    if (cents < 0)
    {
        sign = "-";
        cents = -cents;
    }

    string decimals = (string)(cents % 100);
    if (cents % 100 < 10) decimals = "0" + decimals;

    return sign + (string)(cents / 100) + "." + decimals;
}

// TRUE when RLV is on in the menu and the viewer has it.
integer is_rlv_active()
{
    if (llLinksetDataRead("$rlv_enabled") == "0") return FALSE;
    return (llLinksetDataRead("$rlv_detected") == "1");
}

integer can_animate()
{
    return (llGetPermissionsKey() == llGetOwner() && (llGetPermissions() & PERMISSION_TRIGGER_ANIMATION));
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

// FALSE while Pose Lock keeps them out.
integer can_change_pose(key id)
{
    if (llLinksetDataRead("$anim_lock") != "1") return TRUE;

    if (is_locked_wearer(id))
    {
        send_denied(id, "Pose Lock is on.");
        return FALSE;
    }

    return !refuse_lower_rank(id, "$rank:pose");
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// HEIGHT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The playing pose's height, or Stand Height when nothing plays.
float get_height()
{
    if (g_playing_pose != "") return (float)llLinksetDataRead("$anim_h:" + g_playing_pose);
    if (llLinksetDataRead("$anim_stand") == "1") return (float)llLinksetDataRead("$anim_stand_h");

    return 0.0;
}

// Sends the height to RLV when it changed.
apply_height()
{
    if (!is_rlv_active()) return;
    float height = get_height();
    if (llFabs(height - g_sent_height) < 0.005) return;
    g_sent_height = height;
    llOwnerSay("@adjustheight:1;0;" + format_height(height) + "=force");
}

// FALSE when there is no height to change, or it was refused.
integer change_height(key id, float change)
{
    string data_key = "$anim_stand_h";
    if (g_playing_pose != "") data_key = "$anim_h:" + g_playing_pose;
    else if (llLinksetDataRead("$anim_stand") != "1") return FALSE;
    if (!can_change_pose(id)) return FALSE;

    float height = get_height() + change;
    if (height > HEIGHT_LIMIT) height = HEIGHT_LIMIT;
    if (height < -HEIGHT_LIMIT) height = -HEIGHT_LIMIT;
    if (llFabs(height) < 0.005) llLinksetDataDelete(data_key);
    else llLinksetDataWrite(data_key, format_height(height));
    apply_height();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// POSES AND LAYERS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

play_pose(string pose)
{
    if (llGetInventoryType(pose) != INVENTORY_ANIMATION) return;

    if (!can_animate())
    {
        if (!llGetAttached()) return;
        g_pending_pose = pose;
        llRequestPermissions(llGetOwner(), PERMISSION_TRIGGER_ANIMATION);
        return;
    }

    if (g_playing_pose != "" && g_playing_pose != pose) llStopAnimation(g_playing_pose);
    llStartAnimation(pose);
    g_playing_pose = pose;
    llLinksetDataWrite("$anim_pose", pose);
    apply_height();
}

// Goes through the layers that are on. action: 0 = start them, 1 = stop them, 2 = turn them off.
update_layers(integer action)
{
    integer i;
    list found = llLinksetDataFindKeys("^\\$anim_l:", 0, 1);
    while (found != [])
    {
        string animation = llGetSubString(llList2String(found, 0), 8, -1);
        if (can_animate() && (llGetInventoryType(animation) == INVENTORY_ANIMATION))
        {
            if (action) llStopAnimation(animation);
            else llStartAnimation(animation);
        }

        if (action == 2) llLinksetDataDelete(llList2String(found, 0));
        else ++i;
        found = llLinksetDataFindKeys("^\\$anim_l:", i, 1);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// PARK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Gets past the other sit restrictions, unless the locked wearer parked themselves.
sit_on_ground()
{
    string lifts = "sit,unsit";
    if (llLinksetDataRead("$anim_park_self") == "1" && is_locked_wearer(llGetOwner())) lifts = "";
    llMessageLinked(
        LINK_THIS,
        RLV_FORCE,
        "sitground=force|" + lifts + "|" + llLinksetDataRead("$anim_park") + "|p",
        NULL_KEY
    );
}

// stand_up is FALSE when a Force Sit takes them somewhere else.
unpark(key id, integer stand_up)
{
    if (llLinksetDataRead("$anim_park") == "") return;

    // The locked wearer can only end their own Park
    integer locked_wearer = is_locked_wearer(id);
    if (locked_wearer && llLinksetDataRead("$anim_park_self") != "1")
    {
        send_denied(id, "The collar is locked tight.");
        return;
    }

    if (refuse_lower_rank(id, "$anim_park")) return;
    llLinksetDataDelete("$anim_park");
    llLinksetDataDelete("$anim_park_self");
    llLinksetDataWrite("rlv_req:anim", "");
    llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    if (!stand_up) return;

    // Sent after the restrictions, or Park's own "unsit" would stop it
    string lifts = "unsit";
    if (locked_wearer) lifts = "";
    llMessageLinked(LINK_THIS, RLV_FORCE, "unsit=force|" + lifts + "|" + (string)get_rank(id) + "|p", id);

    if (id != llGetOwner())
    {
        send_message(
            llGetOwner(), "secondlife:///app/agent/" + (string)id + "/about unparked you. You can move again."
        );
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_main_menu(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_MAIN;

    list off_on = ["Off", "On"];
    integer stand_height_on = (llLinksetDataRead("$anim_stand") == "1");
    integer is_parked = (llLinksetDataRead("$anim_park") != "");
    string pose = "None";

    if (g_playing_pose != "") pose = shorten_text(g_playing_pose, MAX_NAME_LENGTH);
    integer rlv_on = is_rlv_active();
    string height = "--";
    if (rlv_on) height = format_height(get_height());

    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Animations\n\n" +
        "▸ Status\n" +
        "  ↳ Pose → " + pose + "\n" +
        "  ↳ Pose Lock → " + llList2String(off_on, llLinksetDataRead("$anim_lock") == "1") + "\n" +
        "  ↳ Layers → " + (string)llLinksetDataCountFound("^\\$anim_l:") + " on\n" +
        "  ↳ Park → " + llList2String(off_on, is_parked) + "\n" +
        "  ↳ Stand Height → " + llList2String(off_on, stand_height_on) + "\n" +
        "  ↳ Height → " + height + "\n\n" +
        DIVIDER + "\n" +
        "Choose Pose to browse the poses.";

    string park_button = "Park";
    if (is_parked) park_button = "Unpark";

    // The height buttons only show when there is a height to change
    string down_button = "--";
    string height_button = "--";
    string up_button = "--";

    if (rlv_on && (g_playing_pose != "" || stand_height_on))
    {
        down_button = "▼";
        height_button = height;
        up_button = "▲";
    }

    llDialog(id, fit_dialog_text(description), [
        "Back", "--", "Help",
        "Height", down_button, "--",
        "Layers", height_button, park_button,
        "Pose Lock", up_button, "Pose"
    ], g_menu_channel);
}

// The poses, or the layers when show_layers is TRUE.
open_list(key id, integer show_layers)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_POSE + show_layers;

    // Count the animations and keep the names on this page
    g_first_shown = (g_first_shown / ANIMATIONS_PER_PAGE) * ANIMATIONS_PER_PAGE;
    integer animation_count = llGetInventoryNumber(INVENTORY_ANIMATION);
    integer attempt;
    for (attempt = 0; attempt < 2; ++attempt)
    {
        g_shown_animations = [];
        g_animation_count = 0;
        integer i;
        for (i = 0; i < animation_count; ++i)
        {
            string animation = llGetInventoryName(INVENTORY_ANIMATION, i);
            if (((llSubStringIndex(animation, LAYER_PREFIX) == 0) == show_layers) &&
                (llSubStringIndex(animation, HIDDEN_PREFIX) != 0))
            {
                if (g_animation_count >= g_first_shown &&
                    g_animation_count < g_first_shown + ANIMATIONS_PER_PAGE)
                {
                    g_shown_animations += [animation];
                }

                ++g_animation_count;
            }
        }

        // This page is gone: look again for the last page
        if (g_first_shown < g_animation_count || g_animation_count == 0) attempt = 2;
        else g_first_shown = ((g_animation_count - 1) / ANIMATIONS_PER_PAGE) * ANIMATIONS_PER_PAGE;
    }

    if (g_animation_count == 0) g_first_shown = 0;

    integer pages = (g_animation_count + ANIMATIONS_PER_PAGE - 1) / ANIMATIONS_PER_PAGE;
    if (pages < 1) pages = 1;
    string description = "\n" + DIVIDER + "\n\n▸ " + llList2String(["Animations", "Layers"], show_layers) +
        " → page " +
        (string)(g_first_shown / ANIMATIONS_PER_PAGE + 1) + " / " + (string)pages + "\n\n";

    integer count = llGetListLength(g_shown_animations);
    list number_buttons;
    integer row;

    for (row = 0; row < 6; ++row)
    {
        if (row < count)
        {
            string animation = llList2String(g_shown_animations, row);
            description += "  ↳ " + (string)(row + 1) + " → ";

            if (show_layers)
            {
                integer is_on = (llLinksetDataRead("$anim_l:" + animation) != "");
                description += shorten_text(
                    llDeleteSubString(animation, 0, llStringLength(LAYER_PREFIX) - 1), MAX_NAME_LENGTH
                ) +
                    " " + llGetSubString("✕✔", is_on, is_on) + "\n";
            }
            else
            {
                description += shorten_text(animation, MAX_NAME_LENGTH) + "\n";
            }

            number_buttons += [(string)(row + 1)];
        }
        else
        {
            number_buttons += ["--"];
        }
    }

    if (count == 0)
    {
        if (show_layers)
        {
            description += "  ↳ None yet: give an animation a name starting with " + LAYER_PREFIX + "\n";
        }
        else
        {
            description += "  ↳ No animations found.\n";
        }
    }

    string playing = "None";
    if (g_playing_pose != "") playing = shorten_text(g_playing_pose, MAX_NAME_LENGTH);
    string status = "  ↳ Playing → " + playing + "\n";
    string footer = "Choose a number to play that pose.";

    if (show_layers)
    {
        status = "  ↳ On → " + (string)llLinksetDataCountFound("^\\$anim_l:") + "\n";
        footer = "Choose a number to turn it on or off.";
    }

    description += "\n▸ Status\n" +
        status +
        "  ↳ Pose Lock → " + llList2String(["Off", "On"], llLinksetDataRead("$anim_lock") == "1") +
        "\n\n" +
        DIVIDER + "\n" + footer;

    string previous_button = "--";
    string next_button = "--";
    if (g_first_shown > 0) previous_button = "◀";
    if (g_first_shown + ANIMATIONS_PER_PAGE < g_animation_count) next_button = "▶";

    llDialog(
        id,
        fit_dialog_text(description),
        ["Back", previous_button, next_button] + llList2List(number_buttons, 3, 5) +
            llList2List(number_buttons, 0, 2) +
            [llList2String(["Stop", "Stop All"], show_layers), "--", "--"],
        g_menu_channel
    );
}

handle_button(key id, string msg)
{
    if (msg == "Help")
    {
        if (llGetInventoryType(HELP_NOTECARD) == INVENTORY_NOTECARD) llGiveInventory(id, HELP_NOTECARD);
        else send_error(id, "The " + HELP_NOTECARD + " notecard is missing from the HUD.");
    }
    else if (msg == "Park")
    {
        // An old dialog can still say Park while they're parked already
        if (llLinksetDataRead("$anim_park") == "")
        {
            if (!is_rlv_active())
            {
                send_error(id, "This needs RLV.");
            }
            else
            {
                // Park also ends Stay Seated, so that has to be allowed too
                integer allowed = TRUE;
                if (llLinksetDataRead("rlv_req:sit") != "")
                {
                    if (is_locked_wearer(id))
                    {
                        if (llLinksetDataRead("$sit_self") != "1")
                        {
                            send_denied(id, "Stay Seated is on.");
                            allowed = FALSE;
                        }
                    }
                    else if (refuse_lower_rank(id, "$rank:sit"))
                    {
                        allowed = FALSE;
                    }
                }

                if (allowed)
                {
                    llLinksetDataWrite("$anim_park", (string)get_rank(id));
                    if (id == llGetOwner()) llLinksetDataWrite("$anim_park_self", "1");
                    else llLinksetDataDelete("$anim_park_self");

                    // Before the restrictions, or Park's own "unsit" would stop it
                    sit_on_ground();
                    llLinksetDataWrite("rlv_req:anim", "unsit");
                    llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);

                    if (id != llGetOwner())
                    {
                        send_message(
                            llGetOwner(),
                            "secondlife:///app/agent/" + (string)id + "/about parked you in place."
                        );
                    }
                }
            }
        }
    }
    else if (msg == "Unpark")
    {
        unpark(id, TRUE);
    }
    else if (msg == "Pose Lock")
    {
        if (is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
        }
        else if (llLinksetDataRead("$anim_lock") != "1")
        {
            llLinksetDataWrite("$anim_lock", "1");
            llLinksetDataWrite("$rank:pose", (string)get_rank(id));
        }
        else if (!refuse_lower_rank(id, "$rank:pose"))
        {
            llLinksetDataDelete("$anim_lock");
            llLinksetDataDelete("$rank:pose");
        }
    }
    else if (msg == "Height")
    {
        if (can_change_pose(id))
        {
            if (llLinksetDataRead("$anim_stand") == "1") llLinksetDataDelete("$anim_stand");
            else llLinksetDataWrite("$anim_stand", "1");
            apply_height();
        }
    }
    else if (msg == "Stop")
    {
        if (can_change_pose(id))
        {
            if (g_playing_pose != "" && can_animate()) llStopAnimation(g_playing_pose);
            g_playing_pose = "";
            llLinksetDataDelete("$anim_pose");
            apply_height();
        }
    }
    else if (msg == "▼")
    {
        change_height(id, -HEIGHT_STEP);
    }
    else if (msg == "▲")
    {
        change_height(id, HEIGHT_STEP);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        g_playing_pose = "";
        g_sent_height = 0.0;
        if (llGetAttached()) llRequestPermissions(llGetOwner(), PERMISSION_TRIGGER_ANIMATION);
    }

    attach(key id)
    {
        if (id)
        {
            // Worn: ask for the permission. The pose starts again when it's given
            g_playing_pose = "";
            g_sent_height = 0.0;
            llRequestPermissions(id, PERMISSION_TRIGGER_ANIMATION);
        }
        else if (can_animate() && (llLinksetDataRead("$ho_leaving") != "1"))
        {
            // Taken off: stop everything, unless a new HUD already plays the same pose
            if (g_playing_pose != "") llStopAnimation(g_playing_pose);
            update_layers(1);
        }
    }

    run_time_permissions(integer permissions)
    {
        if (!(permissions & PERMISSION_TRIGGER_ANIMATION)) return;

        // The settings were wiped: stop what was playing before
        string old_pose = llLinksetDataRead("$anim_stop");
        integer i;

        if (old_pose != "")
        {
            llLinksetDataDelete("$anim_stop");
            if (llGetInventoryType(old_pose) == INVENTORY_ANIMATION) llStopAnimation(old_pose);

            for (i = 0; i < llGetInventoryNumber(INVENTORY_ANIMATION); ++i)
            {
                if (llSubStringIndex(llGetInventoryName(INVENTORY_ANIMATION, i), LAYER_PREFIX) == 0)
                {
                    llStopAnimation(llGetInventoryName(INVENTORY_ANIMATION, i));
                }
            }
        }

        // Older versions had Posture instead of Layers
        if (llLinksetDataRead("$anim_posture") != "")
        {
            llLinksetDataDelete("$anim_posture");
            if (llGetInventoryType("~stiff") == INVENTORY_ANIMATION) llStopAnimation("~stiff");
        }

        string pose = g_pending_pose;
        if (pose == "") pose = llLinksetDataRead("$anim_pose");
        g_pending_pose = "";
        if (pose != "") play_pose(pose);
        else apply_height();
        update_layers(0);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == ANIM_MENU)
        {
            open_main_menu(id);
        }
        else if (num == ANIM_UNPARK)
        {
            if (llGetSubString(str, 0, 3) == "sit|")
            {
                // A Force Sit somewhere else: end Park first, then let them sit
                unpark(id, FALSE);
                llMessageLinked(LINK_THIS, RLV_FORCE, llDeleteSubString(str, 0, 3), id);
            }
            else
            {
                unpark(id, TRUE);
            }
        }
        else if (num == CHAT_COMMAND)
        {
            list words = llParseString2List(llToLower(str), [" "], []);
            string word = llList2String(words, 0);
            string value = llList2String(words, 1);
            integer button_index = llListFindList(["stop", "park", "unpark", "poselock"], [word]);

            if (value == "" && (word == "animations" || word == "pose" || word == "layers"))
            {
                g_first_shown = 0;
                if (word == "animations") open_main_menu(id);
                else open_list(id, word == "layers");
            }
            else if (word == "pose")
            {
                // pose <name>
                string wanted = llToLower(llDeleteSubString(str, 0, 4));
                string pose = "";
                integer i = llGetInventoryNumber(INVENTORY_ANIMATION);

                while (i--)
                {
                    string animation = llGetInventoryName(INVENTORY_ANIMATION, i);
                    if (llToLower(animation) == wanted &&
                        llSubStringIndex(animation, HIDDEN_PREFIX) != 0 &&
                        llSubStringIndex(animation, LAYER_PREFIX) != 0)
                    {
                        pose = animation;
                    }
                }

                if (pose == "")
                {
                    send_error(id, "The animation " + llDeleteSubString(str, 0, 4) + " is missing.");
                }
                else if (!llGetAttached())
                {
                    send_error(id, "Wear the collar HUD to play animations.");
                }
                else if (can_change_pose(id))
                {
                    play_pose(pose);
                }
            }
            else if (button_index != -1 && button_index < 3)
            {
                // stop, park and unpark. With more words after it, it's just talking
                if (value == "")
                {
                    handle_button(id, llList2String(["Stop", "Park", "Unpark"], button_index));
                }
            }
            else if ((word == "up" || word == "down") &&
                llGetListLength(words) < 3 &&
                (value == "" || (string)((integer)value) == value))
            {
                // up or down, with a number of steps
                integer steps = (integer)value;
                if (value == "") steps = 1;

                if (steps < 1 || steps > 100)
                {
                    send_error(id, "Give a number of steps from 1 to 100.");
                }
                else if (!is_rlv_active())
                {
                    send_error(id, "This needs RLV.");
                }
                else if (g_playing_pose == "" && llLinksetDataRead("$anim_stand") != "1")
                {
                    send_error(id, "No pose is playing, and Stand Height is off.");
                }
                else
                {
                    if (word == "down") steps = -steps;

                    if (change_height(id, steps * HEIGHT_STEP))
                    {
                        send_message(id, "Height → " + format_height(get_height()) + "m");
                    }
                }
            }
            else if (button_index == 3 && (value == "on" || value == "off"))
            {
                // poselock on or off
                if ((value == "on") != (llLinksetDataRead("$anim_lock") == "1"))
                {
                    handle_button(id, "Pose Lock");
                }

                if ((value == "on") == (llLinksetDataRead("$anim_lock") == "1"))
                {
                    send_message(id, "Pose Lock → " + value);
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
        else if (num == RLV_CHECKED && str == "1")
        {
            // RLV just started and knows nothing any more: send it again
            g_sent_height = 0.0;
            apply_height();
            if (llLinksetDataRead("$anim_park") != "") sit_on_ground();
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel != g_menu_channel || id != g_menu_user) return;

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
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            return;
        }

        if (g_menu_stage != STAGE_MAIN)
        {
            // The list of poses or layers
            integer is_layers = (g_menu_stage == STAGE_LAYERS);
            if (msg == "Back")
            {
                open_main_menu(id);
                return;
            }

            integer number = (integer)msg;
            if ((msg == "◀") && (g_first_shown > 0))
            {
                g_first_shown -= ANIMATIONS_PER_PAGE;
            }
            else if ((msg == "▶") && (g_first_shown + ANIMATIONS_PER_PAGE < g_animation_count))
            {
                g_first_shown += ANIMATIONS_PER_PAGE;
            }
            else if ((number >= 1) &&
                (number <= llGetListLength(g_shown_animations)) &&
                ((string)number == msg))
            {
                // One of the numbers
                string animation = llList2String(g_shown_animations, number - 1);
                if (!llGetAttached())
                {
                    send_error(id, "Wear the collar HUD to play animations.");
                }
                else if (can_change_pose(id))
                {
                    if (!is_layers)
                    {
                        play_pose(animation);
                    }
                    else if (llLinksetDataRead("$anim_l:" + animation) == "")
                    {
                        llLinksetDataWrite("$anim_l:" + animation, "1");
                        if (can_animate()) llStartAnimation(animation);
                    }
                    else
                    {
                        llLinksetDataDelete("$anim_l:" + animation);
                        if (can_animate()) llStopAnimation(animation);
                    }
                }
            }
            else if (msg == "Stop All")
            {
                if (can_change_pose(id)) update_layers(2);
            }
            else
            {
                handle_button(id, msg);
            }

            open_list(id, is_layers);
            return;
        }

        // The Animations menu
        if (msg == "Back")
        {
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", id);
            return;
        }

        if ((msg == "Pose") || (msg == "Layers"))
        {
            g_first_shown = 0;
            open_list(id, msg == "Layers");
            return;
        }

        handle_button(id, msg);
        open_main_menu(id);
    }

    timer()
    {
        llSetTimerEvent(0.0);
        if (llLinksetDataRead("$anim_park") != "") sit_on_ground();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDeleteFound("^\\$anim_", "");
            llLinksetDataDelete("rlv_req:anim");
            llResetScript();
        }

        if (change & CHANGED_TELEPORT)
        {
            // A teleport makes them stand up: sit them down again
            if (llLinksetDataRead("$anim_park") != "") llSetTimerEvent(REPARK_DELAY);
        }

        if (change & CHANGED_INVENTORY)
        {
            // The pose that was playing is gone
            if (g_playing_pose != "" && llGetInventoryType(g_playing_pose) != INVENTORY_ANIMATION)
            {
                g_playing_pose = "";
                llLinksetDataDelete("$anim_pose");
                apply_height();
            }

            // Forget the heights and layers of animations that are gone
            integer i;
            list found = llLinksetDataFindKeys("^\\$anim_[hl]:", 0, 1);
            while (found != [])
            {
                string data_key = llList2String(found, 0);
                if (llGetInventoryType(llGetSubString(data_key, 8, -1)) == INVENTORY_ANIMATION) ++i;
                else llLinksetDataDelete(data_key);
                found = llLinksetDataFindKeys("^\\$anim_[hl]:", i, 1);
            }
        }
    }
}
