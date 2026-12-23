// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv.lsl
//
//  The RLV menu, with Force Sit and Force TP. The other buttons open menus
//  of other scripts.
//
//    Restrictions  rlv_restrict.lsl
//    Exceptions    rlv_except.lsl
//    Relay         rlv_rmenu.lsl
//    Clear All     lets go of every relay device (rlv_relay.lsl).
//    Secure        restrictions use their "_sec" version, so exceptions of
//                  other objects don't count.
//    Force TP      teleports the wearer to a map link.
//    Force Sit     sits the wearer on something nearby, or on the ground.
//                  Stay Seated keeps them there, also after a relog.
//
//  Second Life can refuse a sit or stand, so Stay Seated looks a few
//  seconds later if it really happened. If not, it goes back to how it was.
//
//  Chat: rlv [on|off] | restrictions | exceptions | relay | stand | unsit
//        sit [<uuid>|ground]
//
//  Saved in linkset data:
//    $rlv_secure   "0" = Secure is off
//    $sit_strict   "1" = Stay Seated is on, $rank:strict = the rank who set it
//    $sit_seat     what they are held on, or "ground"
//    $sit_self     "1" = the wearer sat there themselves
//    $rank:sit     the rank who made them sit
//    rlv_req:sit   the RLV restriction that holds them
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

float   SIT_RANGE             = 20.0;                        // metres
integer MAX_SEATS             = 16;
integer MAX_NAME_LENGTH       = 12;                          // longer names are cut, or the dialog gets too long
float   SIT_WAIT              = 10.0;                        // seconds after a sit before Stay Seated looks if they still sit
float   SEATED_CHECK_INTERVAL = 5.0;
float   LOGIN_WAIT            = 30.0;                        // the same after a login
float   MENU_REFRESH_WAIT     = 1.5;                         // seconds after a sit or stand before the menu comes back
float   SIT_CONFIRM_WAIT      = 5.0;                         // seconds before looking if the sit or stand happened
string  HELP_NOTECARD         = "~RLV_Help";
string  TELEPORT_LIFTS        = "tploc,tplm,tplocal,unsit";  // the collar's own restrictions taken off for a Force TP
integer EXTRA_MEMORY          = 6144;                        // bytes to keep free on top of the Memory Limit setting: looking for seats needs it

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU          = 1000;      // opens the main menu
integer RLV_MENU                  = 3000;      // opens this menu
integer RLV_RESTRICTIONS_MENU     = 3001;      // these open the other menus
integer EXCEPTIONS_MENU           = 3200;
integer RELAY_MENU                = 3100;
integer RELAY_CLEAR               = 3101;      // rlv_rmenu.lsl lets go of the relay devices
integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank|p"
integer RLV_TOGGLE                = 3003;      // turns RLV on ("1") or off ("0")
integer RLV_CHECKED               = 3004;      // the RLV check is done, "1" = RLV was found
integer RLV_SECURE                = 3005;      // rlv_restrict.lsl makes the commands again
integer ANIM_UNPARK               = 4001;      // ends Park. "sit|..." = and then sits them somewhere, see RLV_FORCE
integer LEASH_SET                 = 23274277;  // leash.lsl, "" = let go
integer CHAT_COMMAND              = 7000;      // a chat command, id = who said it
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  DIVIDER    = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
integer RANK_OWNER = 2;

integer STAGE_MAIN     = 0;
integer STAGE_SIT      = 1;
integer STAGE_TELEPORT = 2;
integer SEATS_PER_PAGE = 6;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu
integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;
integer g_no_menu;       // a chat command: don't open the menu after it

// Force Sit
string  g_seat_keys;  // the nearest first, 36 characters each
integer g_seat_page;

// When to do something (llGetTime), 0.0 = nothing to do
float g_seated_check_time;
float g_menu_refresh_time;
float g_confirm_time;

// Looking if a sit or stand happened
integer g_confirm_is_sit;  // FALSE = a stand
string  g_confirm_seat;    // what they should be on, "" = the ground
key     g_confirm_user;    // who hears it when it didn't happen
string  g_old_hold;        // how it was before: "rank|by the wearer|seat", "" = not held
integer g_sit_after_login;

// Force TP
key    g_teleport_user;
string g_teleport_region;
vector g_teleport_position;  // in that region
key    g_teleport_query;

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

// Runs the timer for whatever comes first.
update_timer()
{
    float soonest = g_seated_check_time;
    if (g_menu_refresh_time > 0.0 && (soonest == 0.0 || g_menu_refresh_time < soonest))
    {
        soonest = g_menu_refresh_time;
    }

    if (g_confirm_time > 0.0 && (soonest == 0.0 || g_confirm_time < soonest))
    {
        soonest = g_confirm_time;
    }

    if (soonest == 0.0)
    {
        llSetTimerEvent(0.0);
        return;
    }

    float wait_time = soonest - llGetTime();
    if (wait_time < 0.1) wait_time = 0.1;
    llSetTimerEvent(wait_time);
}

// Tells id when RLV isn't there.
integer check_rlv(key id)
{
    if (llLinksetDataRead("$rlv_enabled") != "0" && llLinksetDataRead("$rlv_detected") == "1")
    {
        return TRUE;
    }

    send_error(id, "RLV isn't active.");

    return FALSE;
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

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// FORCE TP
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// TRUE when id holds the leash. A follow doesn't count.
integer is_leash_holder(key id)
{
    list leash = llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []);
    return ((llList2String(leash, 1) == "0") &&
        (llList2String(leash, 4) != "1") &&
        (llList2String(leash, 0) == (string)id));
}

// Owners, trust, and the wearer while the collar doesn't hold them. While leashed only the holder. Says
// why not.
integer can_teleport(key id)
{
    integer is_wearer = (id == llGetOwner());
    if (llLinksetDataRead("$leash_now") != "")
    {
        if (!is_leash_holder(id))
        {
            // They follow someone, so nobody is holding them
            if (llList2String(llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []), 4) == "1")
            {
                send_error(
                    id,
                    llList2String(["The wearer is", "You're"], is_wearer) +
                        " following someone. Unfollow first."
                );
            }
            else
            {
                send_error(
                    id,
                    llList2String(
                        ["The wearer is leashed. Unleash them first.", "You're leashed. Unleash first."],
                        is_wearer
                    )
                );
            }

            return FALSE;
        }
    }
    else if (id == llGetOwner())
    {
        if (is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
            return FALSE;
        }
    }
    else if (get_rank(id) < 1)
    {
        send_denied(id, "Only Owners, Trust or the leash holder can do that.");
        return FALSE;
    }

    if (is_held_seated())
    {
        send_error(
            id,
            llList2String(
                [
                    "Stay Seated is holding the wearer. Stand them first.",
                    "Stay Seated is holding you. Stand first."
                ],
                is_wearer
            )
        );
    }
    else if (llLinksetDataRead("$anim_park") != "")
    {
        send_error(
            id,
            llList2String(
                ["The wearer is parked. Unpark them first.", "You're parked. Unpark first."], is_wearer
            )
        );
    }
    else
    {
        return TRUE;
    }

    return FALSE;
}

// Reads the map link and asks where the region is. The dataserver event does the teleport.
integer start_teleport(key id, string link)
{
    link = llStringTrim(link, STRING_TRIM);

    // Leave out the "?title=" part
    integer index = llSubStringIndex(link, "?");
    if (index != -1) link = llDeleteSubString(link, index, -1);
    index = llSubStringIndex(link, "/secondlife/");
    list parts = llParseStringKeepNulls(llDeleteSubString(link, 0, index + 11), ["/"], []);
    string region = llStringTrim(llUnescapeURL(llList2String(parts, 0)), STRING_TRIM);
    if ((index == -1) || (region == ""))
    {
        send_error(id, "Paste a map link.");
        return FALSE;
    }

    vector position = <(float)llList2String(
        parts, 1
    ), (float)llList2String(parts, 2), (float)llList2String(parts, 3) > ;

    // Past the edge would be another region
    if (position.x < 0.0) position.x = 0.0;
    if (position.x > 255.0) position.x = 255.0;
    if (position.y < 0.0) position.y = 0.0;
    if (position.y > 255.0) position.y = 255.0;
    if (position.z < 0.0) position.z = 0.0;
    if (position.z > 4096.0) position.z = 4096.0;
    g_teleport_user = id;
    g_teleport_region = region;
    g_teleport_position = position;
    g_teleport_query = llRequestSimulatorData(region, DATA_SIM_POS);

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// FORCE SIT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer is_sitting()
{
    return ((llGetAgentInfo(llGetOwner()) & (AGENT_SITTING | AGENT_ON_OBJECT)) != 0);
}

// What the wearer sits on, or "ground".
string get_seat()
{
    if (llGetAgentInfo(llGetOwner()) & AGENT_ON_OBJECT)
    {
        return (string)llList2Key(llGetObjectDetails(llGetOwner(), [OBJECT_ROOT]), 0);
    }

    return "ground";
}

// TRUE while Stay Seated holds the wearer.
integer is_held_seated()
{
    return (llLinksetDataRead("rlv_req:sit") != "");
}

hold_seated(float wait_time)
{
    if (llLinksetDataRead("rlv_req:sit") != "unsit")
    {
        llLinksetDataWrite("rlv_req:sit", "unsit");
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }

    g_seated_check_time = llGetTime() + wait_time;
    update_timer();
}

release_seated()
{
    llLinksetDataDelete("$sit_self");
    llLinksetDataDelete("$rank:sit");
    llLinksetDataDelete("$sit_seat");
    g_seated_check_time = 0.0;
    update_timer();
    if (!is_held_seated()) return;
    llLinksetDataWrite("rlv_req:sit", "");
    llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
}

// seat is an object's key or "ground". TRUE when the sit was sent.
integer force_sit(key id, string seat)
{
    // The locked wearer can't sit their way out of someone else's Stay Seated or Park
    string lifts = "sit,unsit,sittp";
    if (is_locked_wearer(id))
    {
        if (is_held_seated() && llLinksetDataRead("$sit_self") != "1")
        {
            send_denied(id, "Stay Seated is on.");
            return FALSE;
        }

        if (llLinksetDataRead("$anim_park") != "" && llLinksetDataRead("$anim_park_self") != "1")
        {
            send_denied(id, "Park is on.");
            return FALSE;
        }

        lifts = "";
    }
    else
    {
        // Moving them ends a Stay Seated or Park, so that has to be allowed
        if (is_held_seated())
        {
            if (refuse_lower_rank(id, "$rank:sit")) return FALSE;
        }

        if (refuse_lower_rank(id, "$anim_park")) return FALSE;
    }

    string command = "sitground=force";
    if (seat != "ground")
    {
        command = "sit:" + seat + "=force";

        // Sitting on a part of an object counts as sitting on the whole object
        key root = llList2Key(llGetObjectDetails((key)seat, [OBJECT_ROOT]), 0);
        if (root) seat = (string)root;
    }

    if (llLinksetDataRead("$sit_strict") == "1")
    {
        // Hold them on the new seat. If the sit doesn't happen, the old hold comes back
        string old_hold = "";
        if (is_held_seated())
        {
            old_hold = llLinksetDataRead("$rank:sit") + "|" + llLinksetDataRead("$sit_self") + "|" +
                llLinksetDataRead("$sit_seat");
        }

        if (id == llGetOwner()) llLinksetDataWrite("$sit_self", "1");
        else llLinksetDataDelete("$sit_self");
        llLinksetDataWrite("$rank:sit", (string)get_rank(id));
        llLinksetDataWrite("$sit_seat", seat);
        hold_seated(SIT_WAIT);
        if (g_confirm_time == 0.0) g_old_hold = old_hold;
        g_confirm_is_sit = TRUE;
        g_confirm_seat = seat;
        g_confirm_user = id;
        g_confirm_time = llGetTime() + SIT_CONFIRM_WAIT;
        update_timer();
    }

    string force_message = command + "|" + lifts + "|" + (string)get_rank(id) + "|p";

    // anim.lsl ends Park first, or that would stop the sit
    if (llLinksetDataRead("$anim_park") != "")
    {
        llMessageLinked(LINK_THIS, ANIM_UNPARK, "sit|" + force_message, id);
    }
    else
    {
        llMessageLinked(LINK_THIS, RLV_FORCE, force_message, id);
    }

    return TRUE;
}

// TRUE when it was sent.
integer force_stand(key id)
{
    integer was_held = is_held_seated();
    integer is_allowed = TRUE;

    if (was_held)
    {
        if (is_locked_wearer(id))
        {
            if (is_held_seated() && llLinksetDataRead("$sit_self") != "1")
            {
                send_denied(id, "Stay Seated is on.");
                is_allowed = FALSE;
            }
        }
        else if (refuse_lower_rank(id, "$rank:sit"))
        {
            is_allowed = FALSE;
        }
    }

    if (is_allowed)
    {
        if (llLinksetDataRead("$anim_park") != "")
        {
            // Parked: anim.lsl looks if they may end that, and stands them up
            llMessageLinked(LINK_THIS, ANIM_UNPARK, "", id);
        }
        else
        {
            string lifts = "unsit";
            if (is_locked_wearer(id)) lifts = "";

            // Let go now. If the stand doesn't happen, the old hold comes back
            string old_hold = "";
            if (is_held_seated())
            {
                old_hold = llLinksetDataRead("$rank:sit") + "|" + llLinksetDataRead("$sit_self") + "|" +
                    llLinksetDataRead("$sit_seat");
            }

            release_seated();

            if (was_held)
            {
                if (g_confirm_time == 0.0) g_old_hold = old_hold;
                g_confirm_is_sit = FALSE;
                g_confirm_seat = "";
                g_confirm_user = id;
                g_confirm_time = llGetTime() + SIT_CONFIRM_WAIT;
                update_timer();
            }

            llMessageLinked(
                LINK_THIS, RLV_FORCE, "unsit=force|" + lifts + "|" + (string)get_rank(id) + "|p", id
            );
        }
    }

    return is_allowed;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

close_menu()
{
    llListenRemove(g_menu_listener);
    g_menu_listener = 0;
    g_menu_refresh_time = 0.0;
    update_timer();
}

open_main_menu(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_MAIN;
    g_menu_refresh_time = 0.0;
    update_timer();

    string status = "Checking…";
    string detected = llLinksetDataRead("$rlv_detected");
    if (llLinksetDataRead("$rlv_enabled") == "0") status = "Disabled";
    else if (detected == "1") status = "Enabled";
    else if (detected == "0") status = "Not detected";

    string toggle_button = "Disable";
    if (status == "Disabled") toggle_button = "Enable";
    string secure_text = "On";
    if (llLinksetDataRead("$rlv_secure") == "0") secure_text = "Off";

    // The other buttons only work with RLV
    list buttons = [
        "Back", "--", "Help",
        "--", "--", toggle_button,
        "--", "--", "--",
        "--", "--", "--"
    ];
    if (status == "Enabled")
    {
        buttons = [
            "Back", "--", "Help",
            "Secure", "--", toggle_button,
            "Force Sit", "Force TP", "Restrictions",
            "Relay", "Clear All", "Exceptions"
        ];
    }

    llDialog(
        id,
        "\n" + DIVIDER + "\n\n" +
            "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
            "▸ RLV\n\n" +
            "▸ Status\n" +
            "  ↳ RLV → " + status + "\n" +
            "  ↳ Secure → " + secure_text + "\n" +
            "  ↳ Relay → " +
            llList2String(["Off", "Ask", "Auto"], (integer)llLinksetDataRead("$relay_mode")) + "\n" +
            "  ↳ Relay Sources → " +
            (string)llGetListLength(llParseString2List(llLinksetDataRead("$relay_sources"), [","], [])) +
            "\n" +
            "  ↳ Active Commands → " +
            (string)llGetListLength(llParseString2List(llLinksetDataRead("$sys_active_rlv"), [","], [])) +
            "\n\n" +
            DIVIDER + "\n" +
            "Choose a category to manage.",
        buttons,
        g_menu_channel
    );
}

open_sit_menu(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = STAGE_SIT;

    integer count = llStringLength(g_seat_keys) / 36;
    integer pages = (count + SEATS_PER_PAGE - 1) / SEATS_PER_PAGE;
    if (pages < 1) pages = 1;
    integer sits = is_sitting();

    string previous_button = "--";
    string next_button = "--";

    if (g_seat_page > 0) previous_button = "◀";
    if ((g_seat_page + 1) * SEATS_PER_PAGE < count) next_button = "▶";
    string stand_button = "--";
    if (sits) stand_button = "Stand";

    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Force Sit\n\n" +
        "▸ Objects → " + (string)(g_seat_page + 1) + " / " + (string)pages + "\n";
    list number_buttons;
    integer i;

    for (i = 0; i < SEATS_PER_PAGE; ++i)
    {
        integer seat_index = g_seat_page * SEATS_PER_PAGE + i;
        if (seat_index < count)
        {
            string name = llGetSubString(
                llKey2Name((key)llGetSubString(g_seat_keys, seat_index * 36, seat_index * 36 + 35)),
                0,
                MAX_NAME_LENGTH - 1
            );
            if (name == "") name = "(gone)";
            description += "  ↳ " + (string)(i + 1) + " → " + name + "\n";
            number_buttons += [(string)(i + 1)];
        }
        else
        {
            number_buttons += ["--"];
        }
    }

    if (count == 0) description += "  ↳ Nothing found nearby.\n";
    list buttons = ["Back", previous_button, next_button] + llList2List(number_buttons, 3, 5) +
        llList2List(number_buttons, 0, 2) + ["Stay Seated", stand_button, "Ground"];

    integer stay_seated = (llLinksetDataRead("$sit_strict") == "1");
    description += "\n▸ Status\n" +
        "  ↳ Sitting → " + llGetSubString("✕✔", sits, sits) + "\n" +
        "  ↳ Stay Seated → " + llGetSubString("✕✔", stay_seated, stay_seated) + "\n\n" +
        DIVIDER + "\n" +
        "Choose an object to sit on.";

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

// The RLV menu's buttons, also used by the chat commands. TRUE when another menu opens.
integer handle_main_menu(key id, string msg)
{
    if (msg == "Help")
    {
        if (llGetInventoryType(HELP_NOTECARD) == INVENTORY_NOTECARD) llGiveInventory(id, HELP_NOTECARD);
        else send_error(id, "The " + HELP_NOTECARD + " notecard is missing from the HUD.");
        return FALSE;
    }

    if (msg == "Disable" || msg == "Enable")
    {
        if ((get_rank(id) == RANK_OWNER || id == llGetOwner()) && !is_locked_wearer(id))
        {
            // rlv_core.lsl opens the menu again when it's done. A chat command gets no menu
            key menu_user = id;
            if (g_no_menu) menu_user = NULL_KEY;
            llMessageLinked(LINK_THIS, RLV_TOGGLE, (string)(msg == "Enable"), menu_user);
            return TRUE;
        }

        if (id == llGetOwner()) send_denied(id, "The collar is locked tight.");
        else send_denied(id, "Only an owner can do that.");
        return FALSE;
    }

    // The rest needs RLV
    if (msg == "--") return FALSE;
    if (!check_rlv(id)) return FALSE;

    if (msg == "Restrictions")
    {
        if (is_locked_wearer(id))
        {
            send_denied(id, "The collar is locked tight.");
            return FALSE;
        }

        close_menu();
        llMessageLinked(LINK_THIS, RLV_RESTRICTIONS_MENU, "", id);
        return TRUE;
    }

    if (msg == "Relay")
    {
        close_menu();
        llMessageLinked(LINK_THIS, RELAY_MENU, "", id);
        return TRUE;
    }

    if (msg == "Exceptions")
    {
        if ((get_rank(id) == RANK_OWNER || id == llGetOwner()) && !is_locked_wearer(id))
        {
            close_menu();
            llMessageLinked(LINK_THIS, EXCEPTIONS_MENU, "", id);
            return TRUE;
        }

        if (id == llGetOwner()) send_denied(id, "The collar is locked tight.");
        else send_denied(id, "Only an owner can do that.");
        return FALSE;
    }

    if (msg == "Force Sit")
    {
        // The sensor event shows what it finds
        g_menu_user = id;
        g_seat_page = 0;
        g_menu_stage = STAGE_SIT;

        // The list of objects needs the room. The next MEMORY_REPORT lowers it again
        llSetMemoryLimit(65536);
        llSensor("", NULL_KEY, PASSIVE | ACTIVE, SIT_RANGE, PI);
        return TRUE;
    }

    if (msg == "Secure")
    {
        if ((get_rank(id) == RANK_OWNER || id == llGetOwner()) && !is_locked_wearer(id))
        {
            if (llLinksetDataRead("$rlv_secure") != "0") llLinksetDataWrite("$rlv_secure", "0");
            else llLinksetDataDelete("$rlv_secure");
            llMessageLinked(LINK_THIS, RLV_SECURE, "", id);
        }
        else if (id == llGetOwner())
        {
            send_denied(id, "The collar is locked tight.");
        }
        else
        {
            send_denied(id, "Only an owner can do that.");
        }

        return FALSE;
    }

    if (msg == "Force TP")
    {
        if (can_teleport(id))
        {
            // The text box answers on its own channel, so an old dialog isn't read as a link
            g_menu_user = id;
            g_menu_stage = STAGE_TELEPORT;
            llListenRemove(g_menu_listener);
            g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
            llTextBox(
                id,
                "\n" + DIVIDER + "\n\n▸ RLV → Force TP\n\n" +
                    "  ↳ Paste a map link → maps.secondlife.com/secondlife/Region/128/128/25\n\n" +
                    DIVIDER,
                g_menu_channel - 1
            );
            return TRUE;
        }

        return FALSE;
    }

    if (msg == "Clear All")
    {
        // The menu opens again when it's done
        llMessageLinked(LINK_THIS, RELAY_CLEAR, "", id);
        return TRUE;
    }

    return FALSE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        if (is_held_seated())
        {
            g_seated_check_time = llGetTime() + SIT_WAIT;
            update_timer();
        }
    }

    attach(key id)
    {
        if (id != NULL_KEY && is_held_seated())
        {
            // They were held when they logged off: sit them down again once RLV answers
            g_sit_after_login = (llLinksetDataRead("$rlv_enabled") != "0");
            g_seated_check_time = llGetTime() + LOGIN_WAIT;
            update_timer();
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == RLV_MENU)
        {
            open_main_menu(id);
        }
        else if (num == CHAT_COMMAND)
        {
            // A chat command does what the button does
            list words = llParseString2List(llToLower(str), [" "], []);
            string word = llList2String(words, 0);
            string value = llList2String(words, 1);
            integer button_index = llListFindList(["restrictions", "exceptions", "relay", "sit"], [word]);

            if (word == "rlv" && value == "")
            {
                open_main_menu(id);
            }
            else if (word == "rlv" && (value == "on" || value == "off"))
            {
                g_no_menu = TRUE;

                if (handle_main_menu(id, llList2String(["Disable", "Enable"], value == "on")))
                {
                    send_message(id, "RLV → " + value);
                }

                g_no_menu = FALSE;
            }
            else if (button_index != -1 && value == "")
            {
                handle_main_menu(
                    id, llList2String(["Restrictions", "Exceptions", "Relay", "Force Sit"], button_index)
                );
            }
            else if (word == "sit" || (value == "" && (word == "stand" || word == "unsit")))
            {
                // After "sit" only a UUID or "ground" counts, or it's just talking
                integer is_command = (word != "sit" || value == "ground");
                if ((key)value) is_command = TRUE;

                if (is_command)
                {
                    if (check_rlv(id))
                    {
                        if (word != "sit")
                        {
                            if (is_sitting()) force_stand(id);
                            else if (id == llGetOwner()) send_error(id, "You aren't sitting.");
                            else send_error(id, "The wearer isn't sitting.");
                        }
                        else if (value == "ground" || llGetObjectDetails((key)value, [OBJECT_POS]) != [])
                        {
                            force_sit(id, value);
                        }
                        else
                        {
                            send_error(id, "That object isn't in this region.");
                        }
                    }
                }
            }
        }
        else if (num == RLV_CHECKED)
        {
            // RLV answered after a login: back to where they were held
            if (g_sit_after_login && str == "1" && is_held_seated() && !is_sitting())
            {
                string seat = llLinksetDataRead("$sit_seat");
                if (seat != "")
                {
                    string command = "sit:" + seat + "=force";
                    if (seat == "ground") command = "sitground=force";
                    string lifts = "sit,sittp";
                    if (llLinksetDataRead("$sit_self") == "1" && is_locked_wearer(llGetOwner()))
                    {
                        lifts = "";
                    }

                    llMessageLinked(
                        LINK_THIS,
                        RLV_FORCE,
                        command + "|" + lifts + "|" + llLinksetDataRead("$rank:sit"),
                        NULL_KEY
                    );
                    g_seated_check_time = llGetTime() + SIT_WAIT;
                    update_timer();
                }
            }

            g_sit_after_login = FALSE;
        }
        else if (num == MEMORY_REPORT)
        {
            if (str != "")
            {
                integer memory_limit = llGetUsedMemory() + (integer)str + EXTRA_MEMORY;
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
        if ((channel != g_menu_channel && channel != g_menu_channel - 1) || id != g_menu_user)
        {
            return;
        }

        // The text box and the menus answer on different channels
        if ((channel == g_menu_channel - 1) != (g_menu_stage == STAGE_TELEPORT)) return;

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
            close_menu();
            return;
        }

        g_menu_refresh_time = 0.0;
        update_timer();

        if (g_menu_stage == STAGE_MAIN)
        {
            if (msg == "Back")
            {
                close_menu();
                llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", id);
                return;
            }

            if (!handle_main_menu(id, msg)) open_main_menu(id);
        }
        else if (g_menu_stage == STAGE_TELEPORT)
        {
            g_menu_stage = STAGE_MAIN;
            if (start_teleport(id, msg)) close_menu();
            else open_main_menu(id);
        }
        else if (g_menu_stage == STAGE_SIT)
        {
            if (msg == "Back")
            {
                open_main_menu(id);
                return;
            }

            if (msg == "--")
            {
                // A blank button looks around again
                if (check_rlv(id))
                {
                    llSetMemoryLimit(65536);
                    llSensor("", NULL_KEY, PASSIVE | ACTIVE, SIT_RANGE, PI);
                }
                else
                {
                    open_main_menu(id);
                }

                return;
            }

            integer count = llStringLength(g_seat_keys) / 36;
            integer was_sent;

            if (msg == "◀")
            {
                if (g_seat_page > 0) --g_seat_page;
            }
            else if (msg == "▶")
            {
                if ((g_seat_page + 1) * SEATS_PER_PAGE < count) ++g_seat_page;
            }
            else if (msg == "Stay Seated")
            {
                if (is_locked_wearer(id))
                {
                    send_denied(id, "The collar is locked tight.");
                }
                else if (llLinksetDataRead("$sit_strict") == "1")
                {
                    // This also ends the hold, so both ranks count
                    if (!refuse_lower_rank(id, "$rank:strict"))
                    {
                        if (!refuse_lower_rank(id, "$rank:sit"))
                        {
                            llLinksetDataWrite("$sit_strict", "0");
                            llLinksetDataDelete("$rank:strict");
                            g_confirm_time = 0.0;
                            release_seated();
                        }
                    }
                }
                else
                {
                    llLinksetDataWrite("$sit_strict", "1");
                    llLinksetDataWrite("$rank:strict", (string)get_rank(id));

                    if (is_sitting())
                    {
                        if (id == llGetOwner()) llLinksetDataWrite("$sit_self", "1");
                        else llLinksetDataDelete("$sit_self");
                        llLinksetDataWrite("$rank:sit", (string)get_rank(id));
                        llLinksetDataWrite("$sit_seat", get_seat());
                        hold_seated(SEATED_CHECK_INTERVAL);
                    }
                }
            }
            else if (msg == "Stand")
            {
                was_sent = force_stand(id);
            }
            else if (msg == "Ground")
            {
                was_sent = force_sit(id, "ground");
            }
            else
            {
                integer number = (integer)msg;
                integer seat_index = g_seat_page * SEATS_PER_PAGE + number - 1;
                if (number >= 1 && number <= SEATS_PER_PAGE && seat_index < count)
                {
                    was_sent = force_sit(
                        id, llGetSubString(g_seat_keys, seat_index * 36, seat_index * 36 + 35)
                    );
                }
            }

            // Give the sit or stand a moment before showing the menu again
            if (was_sent)
            {
                g_menu_refresh_time = llGetTime() + MENU_REFRESH_WAIT;
                update_timer();
            }
            else
            {
                open_sit_menu(id);
            }
        }
    }

    dataserver(key query_id, string data)
    {
        if (query_id == g_teleport_query)
        {
            // Now it's known where the region is. No answer means it doesn't exist
            g_teleport_query = NULL_KEY;
            vector target = (vector)data;
            if (target == ZERO_VECTOR) return;

            // Things can have changed in the meantime
            if (!can_teleport(g_teleport_user)) return;
            target += g_teleport_position;
            string lifts = TELEPORT_LIFTS;
            integer rank = get_rank(g_teleport_user);
            string leash_text = "";

            if (is_leash_holder(g_teleport_user))
            {
                // The leash would pull them back, so it comes off first
                if ((integer)llLinksetDataRead("$leash_rank") > rank)
                {
                    rank = (integer)llLinksetDataRead("$leash_rank");
                }

                llMessageLinked(LINK_THIS, LEASH_SET, "", g_teleport_user);
                leash_text = " The leash came off.";
            }

            llMessageLinked(
                LINK_THIS,
                RLV_FORCE,
                "tpto:" + (string)target.x + "/" + (string)target.y + "/" + (string)target.z + "=force|" +
                    lifts + "|" + (string)rank,
                g_teleport_user
            );
            string who = "secondlife:///app/agent/" + (string)llGetOwner() + "/about";
            if (g_teleport_user == llGetOwner()) who = "you";
            send_message(
                g_teleport_user,
                "Sending " + who + " to " + g_teleport_region + " (" +
                    (string)((integer)g_teleport_position.x) + ", " +
                    (string)((integer)g_teleport_position.y) + ", " +
                    (string)((integer)g_teleport_position.z) + ")." + leash_text
            );
        }
    }

    sensor(integer detected)
    {
        if (g_menu_stage != STAGE_SIT) return;
        integer count = detected;
        if (count > MAX_SEATS) count = MAX_SEATS;

        // Joining the list once uses less memory than a growing string
        list found;
        integer i;
        for (i = 0; i < count; ++i)
        {
            found += [llDetectedKey(i)];
        }

        g_seat_keys = llDumpList2String(found, "");
        found = [];
        if (g_seat_page * SEATS_PER_PAGE >= count) g_seat_page = 0;
        open_sit_menu(g_menu_user);
    }

    no_sensor()
    {
        if (g_menu_stage != STAGE_SIT) return;
        g_seat_keys = "";
        g_seat_page = 0;
        open_sit_menu(g_menu_user);
    }

    timer()
    {
        float now = llGetTime() + 0.05;
        if (g_seated_check_time > 0.0 && now >= g_seated_check_time)
        {
            g_seated_check_time = 0.0;

            // Stay Seated: remember what they sit on, and let go when they don't sit any more
            if (is_held_seated())
            {
                integer sits = is_sitting();
                if (!sits && !g_sit_after_login)
                {
                    release_seated();
                }
                else
                {
                    if (sits)
                    {
                        if (get_seat() != llLinksetDataRead("$sit_seat"))
                        {
                            llLinksetDataWrite("$sit_seat", get_seat());
                        }
                    }

                    g_seated_check_time = llGetTime() + SEATED_CHECK_INTERVAL;
                }
            }
        }

        if (g_menu_refresh_time > 0.0 && now >= g_menu_refresh_time)
        {
            g_menu_refresh_time = 0.0;
            if (g_menu_listener != 0 && g_menu_stage == STAGE_SIT) open_sit_menu(g_menu_user);
        }

        if (g_confirm_time > 0.0 && now >= g_confirm_time)
        {
            g_confirm_time = 0.0;

            // The sit or stand didn't happen: back to how it was
            integer has_happened;
            if (g_confirm_is_sit) has_happened = (is_sitting() && get_seat() == g_confirm_seat);
            else has_happened = !is_sitting();

            if (!has_happened)
            {
                if (g_old_hold == "")
                {
                    release_seated();
                }
                else
                {
                    list parts = llParseStringKeepNulls(g_old_hold, ["|"], []);
                    llLinksetDataWrite("$rank:sit", llList2String(parts, 0));
                    if (llList2String(parts, 1) == "1") llLinksetDataWrite("$sit_self", "1");
                    else llLinksetDataDelete("$sit_self");

                    if (llList2String(parts, 2) != "")
                    {
                        llLinksetDataWrite("$sit_seat", llList2String(parts, 2));
                    }
                    else
                    {
                        llLinksetDataDelete("$sit_seat");
                    }

                    hold_seated(SEATED_CHECK_INTERVAL);
                }

                string what = "stand";
                if (g_confirm_is_sit) what = "sit";
                send_error(
                    g_confirm_user,
                    "The " + what + " didn't happen: something else holds " +
                        llList2String(["the wearer.", "you."], g_confirm_user == llGetOwner())
                );
            }
        }

        update_timer();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDelete("$sit_strict");
            llLinksetDataDelete("$rlv_secure");
            llLinksetDataDelete("$sit_self");
            llLinksetDataDelete("$sit_seat");
            llLinksetDataDelete("rlv_req:sit");
            llResetScript();
        }
    }
}
