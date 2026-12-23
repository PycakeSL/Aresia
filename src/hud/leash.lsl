// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  leash.lsl
//
//  The Leash menu, and what keeps the wearer near whoever holds the leash.
//
//    Grab        take the leash, or Unleash to let go.
//    Follow      the wearer follows someone who agrees to it: a leash you
//                can't see.
//    Pass        give the leash to someone else.
//    Anchor      tie the leash to an object.
//    Face        turn the wearer to someone.
//    Length      how far the wearer can go.
//    Yank        pull the wearer close.
//    Get Holder  gives you a leash holder to wear.
//    Configure   how the leash looks and works (leash_cfg.lsl).
//
//  The lists for Pass, Anchor, Face and Follow are in leash_pick.lsl, and
//  following someone to another region is in leash_tp.lsl.
//
//  Only the holder, or the same rank or higher, can change a leash. The
//  wearer can too while unlocked; while locked only the leash they started
//  themselves. The holder can open this menu without having access.
//
//  Chat: leash | grab | unleash | unfollow | yank | length [metres]
//        follow | anchor | pass | face | leashmenu
//
//  Saved in linkset data:
//    $leash_length  metres
//    $leash_now     target|mode|rank|by the wearer|is a follow
//    $leash_holder  who holds it
//    $leash_rank    the rank of who put it on
//    $leash_self    "1" = the wearer started it
//    rlv_req:leash  the leash's RLV restrictions
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Length
float DEFAULT_LENGTH          = 4.0;    // metres
float MAX_LENGTH              = 100.0;  // longest that Custom accepts
float MINIMUM_SAFEZONE_RADIUS = 1.0;    // closest the leash pulls the wearer to the holder. Closer, they'd bump into each other

// When the holder leaves the region
integer MISSING_LEASHER_TIMEOUT   = 420;  // seconds before the leash is released
integer MISSING_LEASHER_NOTI_TIME = 120;  // seconds before the wearer is warned

// How the leash pulls
float LEASH_UPDATE_RATE     = 1.0;   // seconds between checks while the wearer is close
float LEASH_END_UPDATE_RATE = 0.1;   // the same, near the end of the leash
float LEASH_END_PULL_TIME   = 0.15;  // how fast they're put back at the end (lower = harder)
float PULL_SPEED            = 6.0;   // metres a second, when they're far past the end
float MAX_PULL_DISTANCE     = 60.0;  // llMoveToTarget does nothing above about 65 metres

// When the wearer sits too far away
float UNSIT_MARGIN   = 1.0;  // metres past the end of the leash before they're stood up
float UNSIT_INTERVAL = 5.0;  // seconds before that happens again

integer MAX_NAME_LENGTH = 12;                             // longer names are cut, or the dialog gets too long
string  HELP_NOTECARD   = "~Leash_Help";
string  HOLDER_ITEM     = "Aresia - Leash Holder";  // what Get Holder gives, with holder.lsl in it (copy and transfer)

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU             = 1000;      // opens the main menu
integer RLV_FORCE                    = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer CHAT_COMMAND                 = 7000;      // a chat command, id = who said it
integer MEMORY_REPORT                = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                   = 9991;      // settings.lsl says these to id
integer SAY_ERROR                    = 9993;
integer SAY_CHAT                     = 9995;
integer LEASH_CONFIG_REQUEST_UPDATE  = 251422;    // another leash script wants the leash's state again
integer LEASH_MENU                   = 23274274;  // opens this menu, "guest" = the holder, who has no access
integer LEASH_STATE                  = 23274275;  // "target|mode|length", or "" when not leashed
integer LEASH_PICK_MENU              = 23274276;  // leash_pick.lsl opens a list: "pass|guest"
integer LEASH_SET                    = 23274277;  // "target|mode|rank|is a follow", or "" to let go
integer OPEN_CONFIG_MENU             = 52564632;  // leash_cfg.lsl opens its menu
integer LEASH_CONFIG_PARTICLE_UPDATE = 52564634;  // leash_cfg.lsl draws the leash: "0|target|is missing", or "" for none
integer REFRESH_BASE_RESTRICTIONS    = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer LEASH_MODE_AVATAR = 0;  // held by a person
integer LEASH_MODE_OBJECT = 1;  // tied to an object

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_MAIN          = 0;
integer STAGE_LENGTH_CUSTOM = 1;
integer STAGE_LENGTH_PRESET = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The leash
key     g_leash_target = NULL_KEY;  // NULL_KEY = not leashed
integer g_leash_mode;
integer g_leash_rank;               // the rank of who put it on
integer g_started_by_wearer;
integer g_is_follow;
float   g_leash_length;

// The holder isn't in the region
integer g_is_missing;
float   g_missing_time;

// The menu
integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;
integer g_is_guest;      // the holder, who has no access to the collar
integer g_no_menu;       // a chat command: don't open the menu after it

// Pulling
integer g_is_yank_active;
float   g_yank_end_time;
integer g_wearer_is_moving;
integer g_just_moved;
vector  g_turn_to;      // where the holder was at the last pull
integer g_target_handle;
float   g_last_update_time;
float   g_update_rate;  // the timer now, 0.0 = off
float   g_last_unsit_time = -100.0;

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

// One decimal, like "4.0".
string format_length(float length)
{
    string text = (string)length;
    return llGetSubString(text, 0, llSubStringIndex(text, ".") + 1);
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

integer can_change_leash(key id)
{
    string reason = "";
    if (is_locked_wearer(id))
    {
        // The locked wearer can only change a leash they started themselves
        if (g_leash_target != NULL_KEY && !g_started_by_wearer)
        {
            reason = "The collar is locked tight.";
        }
    }
    else if (g_leash_target != NULL_KEY &&
        !(g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target) &&
        id != llGetOwner() &&
        get_rank(id) < g_leash_rank)
    {
        // The rank only counts while someone of it is still on the access list
        string users = "," + llLinksetDataRead("$auth_users") + ",";
        if (g_leash_rank <= 0 ||
            llSubStringIndex(users, ",2,") != -1 ||
            (g_leash_rank == 1 && llSubStringIndex(users, ",1,") != -1))
        {
            reason = "Someone with a higher rank set this.";
        }
    }

    if (reason == "") return TRUE;
    send_denied(id, reason);

    return FALSE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string get_holder_name()
{
    if (g_leash_target == NULL_KEY) return "Nobody";

    if (g_leash_mode == LEASH_MODE_AVATAR)
    {
        return "secondlife:///app/agent/" + (string)g_leash_target + "/about";
    }

    string name = llKey2Name(g_leash_target);
    if (name == "") return "Anchor object (not here)";

    return llGetSubString(name, 0, MAX_NAME_LENGTH - 1);
}

// Tells the other scripts about the leash: its restrictions, how to draw it and who holds it.
update_leash()
{
    list restrictions = [];
    string particle_data = "";
    string leash_state = "";

    if (g_leash_target != NULL_KEY)
    {
        if ((integer)llLinksetDataRead("$leash_strict"))
        {
            string length = format_length(g_leash_length);
            restrictions += ["fly", "tplm", "tploc", "tplure", "tplocal:" + length, "sittp:" + length];
        }

        if (g_leash_mode == LEASH_MODE_AVATAR)
        {
            string target = (string)g_leash_target;
            restrictions += [
                "tplure:" + target + "=add", "accepttp:" + target + "=add",
                "accepttprequest:" + target + "=add"
            ];
        }

        // A follow has nothing to draw
        if (!g_is_follow)
        {
            particle_data = "0|" + (string)g_leash_target + "|" + (string)g_is_missing;
        }

        leash_state = (string)g_leash_target + "|" + (string)g_leash_mode + "|" + (string)g_leash_length;
    }

    string rlv_commands = llDumpList2String(restrictions, ",");
    if (rlv_commands != llLinksetDataRead("rlv_req:leash"))
    {
        llLinksetDataWrite("rlv_req:leash", rlv_commands);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }

    llMessageLinked(LINK_THIS, LEASH_CONFIG_PARTICLE_UPDATE, particle_data, "");
    llMessageLinked(LINK_THIS, LEASH_STATE, leash_state, "");
}

set_leash(key target, integer mode, integer rank, integer by_wearer, integer is_follow)
{
    g_leash_target = target;
    g_leash_mode = mode;
    g_leash_rank = rank;
    g_started_by_wearer = by_wearer;
    g_is_follow = is_follow;
    llLinksetDataWrite("$leash_rank", (string)rank);
    if (by_wearer) llLinksetDataWrite("$leash_self", "1");
    else llLinksetDataDelete("$leash_self");
    if (mode == LEASH_MODE_AVATAR) llLinksetDataWrite("$leash_holder", (string)target);
    else llLinksetDataDelete("$leash_holder");
    llLinksetDataWrite("$leash_now", llDumpList2String([target, mode, rank, by_wearer, is_follow], "|"));
    g_is_missing = FALSE;
    g_missing_time = 0.0;
    update_leash();
    g_update_rate = LEASH_UPDATE_RATE;
    llSetTimerEvent(g_update_rate);
}

clear_leash()
{
    g_leash_target = NULL_KEY;
    g_started_by_wearer = FALSE;
    g_is_follow = FALSE;
    llLinksetDataDelete("$leash_holder");
    llLinksetDataDelete("$leash_rank");
    llLinksetDataDelete("$leash_self");
    llLinksetDataDelete("$leash_now");
    g_is_missing = FALSE;
    g_is_yank_active = FALSE;
    llTargetRemove(g_target_handle);
    llStopMoveToTarget();
    g_wearer_is_moving = FALSE;
    g_update_rate = 0.0;
    llSetTimerEvent(0.0);
    update_leash();
}

// Keeps the wearer within the length of the leash.
update_wearer_position()
{
    if (g_leash_target == NULL_KEY) return;
    g_last_update_time = llGetTime();
    list target_details = llGetObjectDetails(g_leash_target, [OBJECT_POS, OBJECT_VELOCITY]);

    if (target_details == [])
    {
        llTargetRemove(g_target_handle);
        llStopMoveToTarget();
        g_wearer_is_moving = FALSE;

        if (g_update_rate != LEASH_UPDATE_RATE)
        {
            g_update_rate = LEASH_UPDATE_RATE;
            llSetTimerEvent(g_update_rate);
        }

        // The holder left the region: warn the wearer, and let go after a while
        if (!g_is_missing)
        {
            g_is_missing = TRUE;
            g_missing_time = 0.0;
            update_leash();
        }

        g_missing_time += LEASH_UPDATE_RATE;
        if (g_missing_time >= (float)MISSING_LEASHER_TIMEOUT)
        {
            send_message(
                llGetOwner(), get_holder_name() + " has been gone too long, so your leash was released."
            );
            clear_leash();
        }
        else if (g_missing_time >= (float)MISSING_LEASHER_NOTI_TIME &&
            (g_missing_time - LEASH_UPDATE_RATE) < (float)MISSING_LEASHER_NOTI_TIME)
        {
            send_message(
                llGetOwner(),
                get_holder_name() + " is out of range. Your leash is released in " +
                    (string)(MISSING_LEASHER_TIMEOUT - MISSING_LEASHER_NOTI_TIME) + " seconds."
            );
        }

        return;
    }

    if (g_is_missing)
    {
        // Only say they're back if the wearer heard they were gone
        if (g_missing_time >= (float)MISSING_LEASHER_NOTI_TIME)
        {
            send_message(llGetOwner(), get_holder_name() + " is back. Your leash is restored.");
        }

        g_is_missing = FALSE;
        g_missing_time = 0.0;
        update_leash();
    }

    vector target_position = llList2Vector(target_details, 0);
    list wearer_details = llGetObjectDetails(llGetOwner(), [OBJECT_POS, OBJECT_VELOCITY]);
    vector wearer_position = llList2Vector(wearer_details, 0);
    float radius = g_leash_length;

    if (radius < MINIMUM_SAFEZONE_RADIUS) radius = MINIMUM_SAFEZONE_RADIUS;
    float distance = llVecDist(wearer_position, target_position);

    // Check more often near the end of the leash, so it holds like a wall
    float update_rate = LEASH_UPDATE_RATE;
    if (distance +
        (llVecMag(llList2Vector(
            wearer_details, 1
        )) + llVecMag(llList2Vector(target_details, 1))) * LEASH_UPDATE_RATE + 0.5 > radius)
    {
        update_rate = LEASH_END_UPDATE_RATE;
    }

    if (update_rate != g_update_rate)
    {
        g_update_rate = update_rate;
        llSetTimerEvent(update_rate);
    }

    // They sit too far away: stand them up, unless Park or Stay Seated keeps them there
    if (distance > radius + UNSIT_MARGIN &&
        (llGetAgentInfo(llGetOwner()) & (AGENT_SITTING | AGENT_ON_OBJECT)) &&
        llGetTime() - g_last_unsit_time >= UNSIT_INTERVAL &&
        llLinksetDataRead("$rlv_enabled") != "0" &&
        llLinksetDataRead("$rlv_detected") == "1")
    {
        g_last_unsit_time = llGetTime();

        if (llLinksetDataRead("$anim_park") == "" && llLinksetDataRead("rlv_req:sit") == "")
        {
            llMessageLinked(LINK_THIS, RLV_FORCE, "unsit=force|", NULL_KEY);
        }
    }

    // The yank is over
    if (g_is_yank_active && (llGetTime() >= g_yank_end_time)) g_is_yank_active = FALSE;

    if (distance > radius || g_is_yank_active)
    {
        // Put them back just inside the end of the leash
        float pull_time = LEASH_END_PULL_TIME;
        if (g_is_yank_active)
        {
            // Closer than this and they'd bump into each other
            radius = MINIMUM_SAFEZONE_RADIUS;
            pull_time = 0.5;
        }
        else if ((distance - radius) / PULL_SPEED > pull_time)
        {
            // Far past the end, a smooth pull
            pull_time = (distance - radius) / PULL_SPEED;
        }

        vector goal = target_position + llVecNorm(wearer_position - target_position) * (radius - 0.05);

        // On about the same height they keep their own, or a pull would lift them up
        if ((llFabs(target_position.z - wearer_position.z) < 0.5) &&
            (llFabs(target_position.z - wearer_position.z) < radius * 0.5))
        {
            goal.z = wearer_position.z;
        }

        if (llVecDist(wearer_position, goal) > MAX_PULL_DISTANCE)
        {
            goal = wearer_position + llVecNorm(goal - wearer_position) * MAX_PULL_DISTANCE;
        }

        llMoveToTarget(goal, pull_time);
        llTargetRemove(g_target_handle);
        g_target_handle = llTarget(target_position, radius);
        g_wearer_is_moving = TRUE;
        g_turn_to = target_position;
    }
    else
    {
        llStopMoveToTarget();
        g_wearer_is_moving = FALSE;
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_main_menu(key id)
{
    if (g_no_menu) return;

    // A guest loses the menu when they let go of the leash
    if (g_is_guest &&
        !(g_leash_target != NULL_KEY && g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target))
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
        return;
    }

    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_MAIN;

    string point = llLinksetDataRead("$collar_point");
    if (point == "") point = "No collar";
    string target_line = "  ↳ Leashed to → ";
    if (g_is_follow) target_line = "  ↳ Following → ";
    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Leash\n\n" +
        "▸ Status\n" +
        target_line + get_holder_name() + "\n" +
        "  ↳ Length → " + format_length(g_leash_length) + "m\n" +
        "  ↳ Point → " + llGetSubString(point, 0, MAX_NAME_LENGTH - 1) + "\n\n" +
        DIVIDER + "\n" +
        "Choose help to read about the leash.";

    // Cut the text to what fits in a dialog
    string encoded = llStringToBase64(description);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > 508)
    {
        description = llDeleteSubString(description, -2, -1);
        encoded = llStringToBase64(description);
    }

    // Leashed: Unleash. While anchored it takes the place of Anchor
    string leash_button = "Grab";
    if (id == llGetOwner()) leash_button = "Follow";
    string anchor_button = "Anchor";
    string yank_button = "--";

    if (g_leash_target != NULL_KEY)
    {
        leash_button = "Unleash";

        if (g_is_follow)
        {
            leash_button = "Unfollow";
        }
        else if (g_leash_mode == LEASH_MODE_OBJECT)
        {
            leash_button = "--";
            anchor_button = "Unleash";
        }

        yank_button = "Yank";
    }

    llDialog(id, description, [
        "Back", "--", "Help",
        "Length", "Face", yank_button,
        leash_button, anchor_button, "Pass",
        "Get Holder", "--", "Configure"
    ], g_menu_channel);
}

open_length_menu(key id)
{
    if (g_no_menu) return;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_LENGTH_PRESET;
    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Leash\n\n" +
        "▸ Length\n" +
        "  ↳ Current → " + format_length(g_leash_length) + "m\n\n" +
        DIVIDER + "\n" +
        "Pick a length, or Custom to type one.";
    llDialog(id, description, [
        "Back", "--", "Custom",
        "1m", "2m", "3m",
        "4m", "5m", "6m",
        "8m", "10m", "12m"
    ], g_menu_channel);
}

// leash_pick.lsl shows the list, and opens this menu again after it.
open_pick_list(key id, string list_name)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = 0;
    llMessageLinked(LINK_THIS, LEASH_PICK_MENU, list_name + "|" + (string)g_is_guest, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The main menu's buttons, also used by the chat commands. TRUE when another menu opened.
integer handle_button(key id, string msg)
{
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
    else if (msg == "Length")
    {
        if (can_change_leash(id))
        {
            open_length_menu(id);
            return TRUE;
        }
    }
    else if (msg == "Face")
    {
        // The locked wearer can't use Face while leashed
        if (g_leash_target != NULL_KEY && is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
        }
        else
        {
            open_pick_list(id, "face");
            return TRUE;
        }
    }
    else if (msg == "Grab" || msg == "Follow")
    {
        if (g_leash_target != NULL_KEY)
        {
            // Someone else took the leash while this menu was open
            string who_holds = get_holder_name() + " already holds";
            if (g_leash_target == id) who_holds = "You already hold";
            llMessageLinked(LINK_THIS, SAY_ERROR, who_holds + " the leash.", id);
        }
        else if (id == llGetOwner())
        {
            // The wearer picks someone to follow
            if (can_change_leash(id))
            {
                open_pick_list(id, "follow");
                return TRUE;
            }
        }
        else
        {
            set_leash(id, LEASH_MODE_AVATAR, get_rank(id), FALSE, FALSE);
            send_message(id, "You took secondlife:///app/agent/" + (string)llGetOwner() + "/about's leash.");
            send_message(llGetOwner(), "secondlife:///app/agent/" + (string)id + "/about took your leash.");
        }
    }
    else if (msg == "Unleash" || msg == "Unfollow")
    {
        if (g_leash_target != NULL_KEY && can_change_leash(id))
        {
            string msg_user = "You unleashed secondlife:///app/agent/" + (string)llGetOwner() + "/about.";
            if (id == llGetOwner()) msg_user = "You unleashed yourself.";
            string msg_wearer = " unleashed you.";
            if (g_is_follow)
            {
                msg_user = "The follow ended.";
                msg_wearer = " ended your follow.";
            }
            else if (g_leash_mode == LEASH_MODE_OBJECT)
            {
                // Anchored: untie it from the object
                string object_name = llKey2Name(g_leash_target);
                if (object_name == "") object_name = "the anchor";
                msg_user = "You untie the leash from " + object_name + ".";
                msg_wearer = " untied your leash from " + object_name + ".";
            }

            if (id != llGetOwner())
            {
                send_message(llGetOwner(), "secondlife:///app/agent/" + (string)id + "/about" + msg_wearer);
            }

            clear_leash();
            send_message(id, msg_user);
        }
    }
    else if (msg == "Yank")
    {
        // Never the locked wearer, not even on their own leash
        if (is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
        }
        else if (g_leash_target != NULL_KEY && can_change_leash(id))
        {
            // Stand them up first, unless Park or a higher rank's Stay Seated holds them
            string users = "," + llLinksetDataRead("$auth_users") + ",";
            integer rank = 2;

            if (id != llGetOwner())
            {
                rank = get_rank(id);
                if (g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target && g_leash_rank > rank)
                {
                    rank = g_leash_rank;
                }
            }

            string lifts = "unsit";
            if (llLinksetDataRead("$anim_park") != "")
            {
                lifts = "";
            }
            else if (llLinksetDataRead("rlv_req:sit") != "")
            {
                integer sit_rank = (integer)llLinksetDataRead("$rank:sit");
                if (rank < sit_rank &&
                    (sit_rank <= 0 ||
                        llSubStringIndex(users, ",2,") != -1 ||
                        (sit_rank == 1 && llSubStringIndex(users, ",1,") != -1)))
                {
                    lifts = "";
                }
            }

            llMessageLinked(LINK_THIS, RLV_FORCE, "unsit=force|" + lifts + "|" + (string)rank, id);
            g_yank_end_time = llGetTime() + 2.0;
            g_is_yank_active = TRUE;
            update_wearer_position();

            if (id != llGetOwner())
            {
                send_message(
                    llGetOwner(), "secondlife:///app/agent/" + (string)id + "/about yanked your leash."
                );
            }
        }
    }
    else if (msg == "Anchor")
    {
        if (can_change_leash(id))
        {
            open_pick_list(id, "anchor");
            return TRUE;
        }
    }
    else if (msg == "Pass")
    {
        if (can_change_leash(id))
        {
            open_pick_list(id, "pass");
            return TRUE;
        }
    }
    else if (msg == "Get Holder")
    {
        // It has to be copyable, and transferable for anyone but the wearer
        integer perms = llGetInventoryPermMask(HOLDER_ITEM, MASK_OWNER);
        if (llGetInventoryType(HOLDER_ITEM) != INVENTORY_OBJECT)
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "There's no leash holder in the HUD.", id);
        }
        else if (!(perms & PERM_COPY) || (id != llGetOwner() && !(perms & PERM_TRANSFER)))
        {
            llMessageLinked(
                LINK_THIS, SAY_ERROR, "The HUD's leash holder needs copy and transfer permissions.", id
            );
        }
        else
        {
            llGiveInventory(id, HOLDER_ITEM);
            send_message(id, "Here's a leash holder. Wear it while you hold the leash.");
        }
    }
    else if (msg == "Configure")
    {
        // leash_cfg.lsl looks after No Escape itself
        if (g_is_guest)
        {
            send_denied(id, "You don't have access to this collar.");
        }
        else
        {
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            llMessageLinked(LINK_THIS, OPEN_CONFIG_MENU, "", id);
            return TRUE;
        }
    }

    return FALSE;
}

// FALSE when it was refused.
integer set_leash_length(key id, float length)
{
    if (length <= 0.0 || length > MAX_LENGTH)
    {
        llMessageLinked(
            LINK_THIS, SAY_ERROR, "The length must be 0.1 to " + format_length(MAX_LENGTH) + " m.", id
        );
        open_length_menu(id);
        return FALSE;
    }

    if (!can_change_leash(id))
    {
        open_main_menu(id);
        return FALSE;
    }

    g_leash_length = length;
    llLinksetDataWrite("$leash_length", (string)length);
    update_leash();
    open_main_menu(id);

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        // A reset drops the leash. After an update the old HUD's leash goes on
        list old_leash = llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []);
        llLinksetDataWrite("rlv_req:leash", "");
        llLinksetDataDelete("$leash_holder");
        llLinksetDataDelete("$leash_rank");
        llLinksetDataDelete("$leash_self");
        llLinksetDataDelete("$leash_now");
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
        llMessageLinked(LINK_THIS, LEASH_CONFIG_PARTICLE_UPDATE, "", "");
        llMessageLinked(LINK_THIS, LEASH_STATE, "", "");

        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        g_leash_length = (float)llLinksetDataRead("$leash_length");
        if (g_leash_length <= 0.0) g_leash_length = DEFAULT_LENGTH;
        if ((llLinksetDataRead("$ho_restart") == "1") &&
            ((key)llList2String(old_leash, 0) != NULL_KEY) &&
            (llList2String(old_leash, 0) != ""))
        {
            set_leash(
                (key)llList2String(old_leash, 0),
                (integer)llList2String(old_leash, 1),
                (integer)llList2String(old_leash, 2),
                (integer)llList2String(old_leash, 3),
                (integer)llList2String(old_leash, 4)
            );
        }
    }

    on_rez(integer start_param)
    {
        if (g_leash_target != NULL_KEY)
        {
            g_update_rate = LEASH_UPDATE_RATE;
            llSetTimerEvent(g_update_rate);
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if ((channel != g_menu_channel && channel != g_menu_channel - 1) || id != g_menu_user)
        {
            return;
        }

        // A text box answers on its own channel, so an old dialog isn't read as a length
        if ((channel == g_menu_channel - 1) != (g_menu_stage == STAGE_LENGTH_CUSTOM)) return;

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

        integer is_holder = (g_leash_target != NULL_KEY &&
            g_leash_mode == LEASH_MODE_AVATAR &&
            id == g_leash_target);

        // Without access, only the holder keeps the menu, as a guest
        if (!g_is_guest && !has_access)
        {
            if (!is_holder)
            {
                send_denied(id, "You don't have access to this collar.");
                llListenRemove(g_menu_listener);
                g_menu_listener = 0;
                return;
            }

            g_is_guest = TRUE;
        }

        if (g_is_guest && !is_holder)
        {
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            send_denied(id, "You don't have access to this collar.");
            return;
        }

        if (g_menu_stage == STAGE_LENGTH_CUSTOM)
        {
            set_leash_length(id, (float)llStringTrim(msg, STRING_TRIM));
            return;
        }

        if (g_menu_stage == STAGE_LENGTH_PRESET)
        {
            if (msg == "Back")
            {
                open_main_menu(id);
            }
            else if (msg == "--")
            {
                open_length_menu(id);
            }
            else if (msg == "Custom")
            {
                g_menu_stage = STAGE_LENGTH_CUSTOM;
                llListenRemove(g_menu_listener);
                g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                llTextBox(
                    id,
                    "\n" + DIVIDER + "\n\n" +
                        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
                        "▸ Leash\n\n" +
                        "▸ Length\n" +
                        "  ↳ Current → " + format_length(g_leash_length) + "m\n\n" +
                        DIVIDER + "\n" +
                        "Enter a length in metres (0.1 to " + format_length(MAX_LENGTH) + ").",
                    g_menu_channel - 1
                );
            }
            else
            {
                set_leash_length(id, (float)llGetSubString(msg, 0, -2));
            }

            return;
        }

        // The Leash menu
        if (msg == "Back")
        {
            llListenRemove(g_menu_listener);
            g_menu_listener = 0;
            if (!g_is_guest) llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", id);
            return;
        }

        if (!handle_button(id, msg)) open_main_menu(id);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == LEASH_MENU || (num == CHAT_COMMAND && llToLower(str) == "leashmenu"))
        {
            g_is_guest = (str == "guest");
            open_main_menu(id);
        }
        else if (num == CHAT_COMMAND)
        {
            // A chat command does what the button does, without opening the menu again
            list words = llParseString2List(llToLower(str), [" "], []);
            string value = llList2String(words, 1);
            integer button_index = llListFindList(
                [
                    "leash", "grab", "unleash", "unfollow", "yank", "length", "follow", "anchor", "pass",
                    "face"
                ],
                [llList2String(words, 0)]
            );

            // Only length takes a number. With more words after it, it's just talking
            if (button_index == -1 || (value != "" && (button_index != 5 || (float)value == 0.0)))
            {
                return;
            }

            integer was_guest = g_is_guest;
            g_is_guest = FALSE;
            integer menu_opened = FALSE;
            if (value != "")
            {
                // length <metres>
                g_no_menu = TRUE;
                integer was_set = set_leash_length(id, (float)value);
                g_no_menu = FALSE;
                if (was_set) send_message(id, "Length → " + format_length(g_leash_length) + "m");
            }
            else if (button_index == 6 && id != llGetOwner())
            {
                send_denied(id, "Only the wearer can do that.");
            }
            else
            {
                menu_opened = handle_button(
                    id,
                    llList2String(
                        [
                            "Grab", "Grab", "Unleash", "Unleash", "Yank", "Length", "Follow", "Anchor",
                            "Pass", "Face"
                        ],
                        button_index
                    )
                );
            }

            if (!menu_opened) g_is_guest = was_guest;
        }
        else if (num == LEASH_SET)
        {
            // From leash_pick.lsl or a plugin, which checked it already
            if (str == "")
            {
                clear_leash();
            }
            else
            {
                list parts = llParseStringKeepNulls(str, ["|"], []);
                set_leash(
                    (key)llList2String(parts, 0),
                    (integer)llList2String(parts, 1),
                    (integer)llList2String(parts, 2),
                    (id == llGetOwner()),
                    (integer)llList2String(parts, 3)
                );
            }
        }
        else if (num == LEASH_CONFIG_REQUEST_UPDATE)
        {
            update_leash();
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

    timer()
    {
        if (g_leash_target != NULL_KEY) update_wearer_position();
        else llSetTimerEvent(0.0);
    }

    not_at_target()
    {
        // This runs many times a second: a few updates are enough
        if (llGetTime() - g_last_update_time >= 0.25) update_wearer_position();
    }

    at_target(integer handle, vector target_position, vector our_position)
    {
        if ((integer)llLinksetDataRead("$leash_turn") && g_just_moved)
        {
            // Turn them to the holder (RLV), when they look somewhere else
            vector direction = g_turn_to - llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
            vector facing = <1, 0, 0> * llList2Rot(llGetObjectDetails(llGetOwner(), [OBJECT_ROT]), 0);
            float angle_diff = llFabs(llAtan2(direction.x, direction.y) - llAtan2(facing.x, facing.y));

            if (angle_diff > PI) angle_diff = (2.0 * PI) - angle_diff;

            if (angle_diff > 0.26)
            {
                direction.z = 0.0;
                if (llLinksetDataRead("$rlv_enabled") != "0" &&
                    llLinksetDataRead("$rlv_detected") == "1" &&
                    llVecMag(direction) >= 0.01)
                {
                    llOwnerSay("@setrot:" + (string)llAtan2(direction.x, direction.y) + "=force");
                }
            }

            g_just_moved = FALSE;
        }

        llStopMoveToTarget();

        if (g_wearer_is_moving)
        {
            g_just_moved = TRUE;
            g_wearer_is_moving = FALSE;
        }
        else
        {
            // They arrived: stop looking for the target, or this keeps running
            llTargetRemove(g_target_handle);
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDelete("$leash_length");
            llResetScript();
        }
    }
}
