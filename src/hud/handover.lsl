// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  handover.lsl   (in the HUD, next to main.lsl)
//
//  Moves everything from an old HUD to a new one. The wearer adds the new
//  HUD while the old one is still worn, and then:
//
//    1. The new HUD asks if there is an old one ("ho_hello").
//    2. The old HUD asks the wearer if everything should move.
//    3. Yes: the old HUD sends its settings and animations. The new HUD
//       restarts its scripts with them, says when it's ready, and the old
//       HUD wipes itself and comes off.
//       No: the new HUD starts fresh and the old one is wiped, or the new
//       one comes off if the old one is locked.
//       No answer: nothing moves, and the old HUD stays in charge.
//
//  Settings → Import asks the same question again at any time.
//
//  Every HUD out there has the old HUD's half of this, so later versions
//  have to keep understanding these messages (HANDOVER_CHANNEL):
//
//    ho_hello|<version>[|import]  new: is there an old HUD?
//    ho_wait               old: the wearer is being asked
//    ho_free               old: No, start fresh
//    ho_off                old: No, come off
//    ho_no                 old: No to Import
//    ho_late               old: no answer
//    ho_g|0                old: Yes, get ready
//    ho_d|<number>|<data>  old: linkset data, "key=value&", escaped
//    ho_a|<number>|<name>  old: an animation it has
//    ho_e|<number>         old: that was everything
//    ho_ack|<number>|<1 = send me that animation>  new: got it
//    ho_ready              new: everything is on, you can go
//
//  Saved in linkset data:
//    $ho_done     "1" = this HUD is set up
//    $ho_half     "1" = a move isn't finished yet
//    $ho_beside   "1" = worn next to an old HUD that is in charge
//    $ho_stopped  "1" = the other scripts are stopped
//    $ho_restart  "1" = the scripts restart with an old HUD's settings
//    $ho_leaving  "1" = this HUD is coming off, the new one takes over
//    $ho_worn     this HUD's key when it was put on
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

float   START_DELAY     = 1.0;    // seconds after wearing before looking for an old HUD
float   HELLO_INTERVAL  = 2.0;    // seconds between questions
integer MAX_HELLO_TRIES = 3;
integer MAX_LATE_TRIES  = 30;     // when an old HUD may still be logging in
float   BESIDE_INTERVAL = 10.0;   // seconds between looks if the old HUD is still worn
float   ANSWER_TIMEOUT  = 120.0;  // seconds the wearer has to answer
float   RESEND_INTERVAL = 5.0;    // seconds before a message is sent again
integer MAX_SEND_TRIES  = 4;
float   RECEIVE_TIMEOUT = 30.0;   // seconds the new HUD waits for the next message
float   RLV_TIMEOUT     = 45.0;   // seconds the new HUD waits for RLV after the restart
float   READY_INTERVAL  = 6.0;    // seconds before the new HUD says it's ready again
integer MAX_READY_TRIES = 8;      // then the new HUD gives up and comes off
integer MAX_DONE_TRIES  = 24;     // how often the old HUD looks if the new one is ready
integer MAX_DATA_LENGTH = 900;    // characters of data per message

// Not copied: what each HUD finds out or makes itself. Everything else is, known or not
list KEYS_NOT_COPIED = [
    "$item_", "$collar_", "$rlv_detected", "$rlv_version", "$sys_active_rlv",
    "$rlv_cats", "$rlv_def:", "$rlv_nc", "$relay_ask:", "$hud_name", "$anim_stop",
    "$ho_", "$leash_menu_", "$anchor_menu_", "$face_menu_", "plugin_"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CHANNELS AND LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer HANDOVER_CHANNEL = -48120129;  // HUD to HUD
integer COLLAR_CHANNEL   = -48120128;  // the worn collar, the same as in collar.lsl and main.lsl
integer RLV_CHECKED      = 3004;       // the RLV check is done
integer IMPORT_SETTINGS  = 5003;       // Settings → Import was pressed
integer MEMORY_REPORT    = 9990;       // bytes to keep free, or "" to say the memory use

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// STEPS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer STEP_IDLE = 0;

// The new HUD
integer STEP_START           = 1;  // just worn
integer STEP_SEARCH          = 2;  // asked if there is an old HUD
integer STEP_WAIT_FOR_ANSWER = 3;  // the old HUD asks the wearer
integer STEP_RECEIVE         = 4;
integer STEP_RESTART         = 5;  // the scripts run again and are reset next
integer STEP_WAIT_FOR_RLV    = 6;
integer STEP_WAIT_FOR_OLD    = 7;  // ready, the old HUD can go
integer STEP_PREPARE         = 8;  // stopping the scripts and wiping
integer STEP_BESIDE          = 9;  // nothing moved, the old HUD is in charge

// The old HUD
integer STEP_ASK          = 11;
integer STEP_SEND         = 12;
integer STEP_WAIT_FOR_NEW = 13;  // everything was sent

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WHAT TO DO
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// With the other scripts
integer SCRIPTS_STOP  = 0;
integer SCRIPTS_RUN   = 1;
integer SCRIPTS_RESET = 2;

// After a restart
integer RESTART_ALONE  = 0;  // there is no old HUD to tell
integer RESTART_MOVED  = 1;  // tell the old HUD when it's ready
integer RESTART_BESIDE = 2;  // the old HUD stays in charge

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_step;
key     g_other_hud;
integer g_tries;
integer g_is_import;  // it started with Settings → Import

// The new HUD
integer g_restart_type;
integer g_old_may_be_late;  // the old HUD may still be logging in

// Moving
integer g_message_number;  // being sent, or the next one expected
string  g_data;            // not sent or not saved yet
integer g_keys_read;
integer g_animations_sent;
string  g_last_message;
string  g_no_copy_animations;

// The question
integer g_menu_channel;
integer g_menu_listener;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Not through settings.lsl, because this HUD may be gone right after. A ":" as the name means
// settings.lsl is just saying something, so the real name comes from $hud_name.
send_message(key id, string msg)
{
    string old_name = llGetObjectName();
    if ((old_name == ":") && (llLinksetDataRead("$hud_name") != ""))
    {
        old_name = llLinksetDataRead("$hud_name");
    }

    llSetObjectName(":");
    llRegionSayTo(id, 0, msg);
    llSetObjectName(old_name);
}

set_step(integer step, float seconds)
{
    g_step = step;
    llSetTimerEvent(seconds);
}

// Stops, runs or resets every other script in the HUD.
control_scripts(integer action)
{
    string this_script = llGetScriptName();
    integer i = llGetInventoryNumber(INVENTORY_SCRIPT);
    while (i--)
    {
        string script = llGetInventoryName(INVENTORY_SCRIPT, i);
        if (script != this_script)
        {
            if (action == SCRIPTS_RESET) llResetOtherScript(script);
            else llSetScriptState(script, action);
        }
    }

    if (action) llLinksetDataDelete("$ho_stopped");
    else llLinksetDataWrite("$ho_stopped", "1");
}

clear_restrictions()
{
    if ((llLinksetDataRead("$rlv_enabled") != "0") && (llLinksetDataRead("$rlv_detected") == "1"))
    {
        llOwnerSay("@clear");
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THE OTHER HUD
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

send_to_other(string msg)
{
    llRegionSayTo(g_other_hud, HANDOVER_CHANNEL, msg);
}

// Another HUD the wearer has on, made by the same creator.
integer is_our_hud(key hud)
{
    if (hud == llGetKey() || llGetOwnerKey(hud) != llGetOwner()) return FALSE;
    list details = llGetObjectDetails(hud, [OBJECT_ATTACHED_POINT, OBJECT_CREATOR]);
    integer point = llList2Integer(details, 0);

    return ((point >= ATTACH_HUD_CENTER_2) &&
        (point <= ATTACH_HUD_BOTTOM_RIGHT) &&
        (llList2Key(details, 1) == llGetCreator()));
}

integer is_worn(key hud)
{
    return (llList2Integer(llGetObjectDetails(hud, [OBJECT_ATTACHED_POINT]), 0) != 0);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THE NEW HUD
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Worn and not set up yet: look for an old HUD. Otherwise make sure the scripts run.
start_handover()
{
    set_step(STEP_IDLE, 0.0);
    g_is_import = FALSE;
    g_other_hud = NULL_KEY;

    // The key changes at every login, so the wearer logged out in between
    string old_key = llLinksetDataRead("$ho_worn");
    if ((old_key != "") && (old_key != (string)llGetKey())) g_old_may_be_late = TRUE;
    llLinksetDataDelete("$ho_leaving");
    llLinksetDataDelete("$ho_restart");
    if (llLinksetDataRead("$ho_half") != "") llLinksetDataDelete("$ho_done");

    if (llGetAttached() && llLinksetDataRead("$ho_done") == "")
    {
        llLinksetDataWrite("$ho_worn", (string)llGetKey());

        // A move was cut off: keep the scripts still, the old HUD may be running the same settings
        if (llLinksetDataRead("$ho_half") != "") control_scripts(SCRIPTS_STOP);
        set_step(STEP_START, START_DELAY);
    }
    else if (llLinksetDataRead("$ho_stopped") != "")
    {
        control_scripts(SCRIPTS_RUN);
    }
}

ask_for_old_hud()
{
    string msg = "ho_hello|" + llLinksetDataRead("$item_version");
    if (g_is_import) msg += "|import";
    ++g_tries;
    llRegionSayTo(llGetOwner(), HANDOVER_CHANNEL, msg);
}

// Nothing may be left of a move that was cut off.
wipe_new_hud()
{
    string pose = llLinksetDataRead("$anim_pose");
    clear_restrictions();
    llLinksetDataReset();
    if (pose != "") llLinksetDataWrite("$anim_stop", pose);
    llLinksetDataWrite("$ho_stopped", "1");
    llLinksetDataWrite("$ho_half", "1");
    llLinksetDataWrite("$ho_worn", (string)llGetKey());
    g_message_number = 1;
    g_data = "";
}

// Saves the complete "key=value&" parts. What's cut in two waits for the next message.
save_data()
{
    integer end = llSubStringIndex(g_data, "&");
    while (end != -1)
    {
        string record = llGetSubString(g_data, 0, end - 1);
        g_data = llDeleteSubString(g_data, 0, end);
        integer equals = llSubStringIndex(record, "=");
        if (equals > 0)
        {
            string data_key = llUnescapeURL(llGetSubString(record, 0, equals - 1));
            integer i = llGetListLength(KEYS_NOT_COPIED);
            while (i--)
            {
                if (llSubStringIndex(data_key, llList2String(KEYS_NOT_COPIED, i)) == 0)
                {
                    data_key = "";
                }
            }

            if (data_key != "")
            {
                llLinksetDataWrite(data_key, llUnescapeURL(llDeleteSubString(record, 0, equals)));
            }
        }

        end = llSubStringIndex(g_data, "&");
    }
}

// The other scripts restart with the new settings, as after a relog.
restart_scripts(integer type)
{
    g_restart_type = type;
    llLinksetDataWrite("$ho_half", "1");
    llLinksetDataWrite("$ho_beside", "1");

    if (type != 2)
    {
        llLinksetDataWrite("$ho_done", "1");
        llLinksetDataDelete("$ho_worn");
    }

    llLinksetDataWrite("$ho_restart", "1");
    control_scripts(SCRIPTS_RUN);

    // They count as stopped until they are reset
    llLinksetDataWrite("$ho_stopped", "1");
    set_step(STEP_RESTART, 1.0);
}

// Nothing was moved. A HUD that isn't set up yet waits beside the old one.
stay_beside()
{
    set_step(STEP_IDLE, 0.0);
    if (llLinksetDataRead("$ho_done") == "1") return;
    llLinksetDataWrite("$ho_beside", "1");
    g_old_may_be_late = TRUE;
    g_tries = 0;
    set_step(STEP_BESIDE, BESIDE_INTERVAL);
}

// The old HUD still has everything a cut-off move left here.
handle_no_answer()
{
    if (llLinksetDataRead("$ho_half") == "")
    {
        stay_beside();
    }
    else
    {
        wipe_new_hud();
        restart_scripts(RESTART_BESIDE);
    }
}

handle_no_old_hud()
{
    if (llLinksetDataRead("$ho_half") != "") restart_scripts(RESTART_ALONE);
    else if (is_worn(g_other_hud) || (llLinksetDataRead("$ho_done") == "1")) stay_beside();
    else finish_handover();
}

// This HUD is set up and in charge. The collar gets the whole state.
finish_handover()
{
    set_step(STEP_IDLE, 0.0);
    g_old_may_be_late = FALSE;
    llLinksetDataWrite("$ho_done", "1");
    llLinksetDataDelete("$ho_beside");
    llLinksetDataDelete("$ho_worn");
    llLinksetDataDelete("$ho_half");
    llLinksetDataDelete("$ho_restart");
    llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, "sync");
}

// Worn again, it asks again.
take_off_new_hud()
{
    set_step(STEP_IDLE, 0.0);
    llLinksetDataDelete("$ho_beside");
    if (llLinksetDataRead("$ho_half") != "") control_scripts(SCRIPTS_STOP);
    clear_restrictions();
    llRequestPermissions(llGetOwner(), PERMISSION_ATTACH);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THE OLD HUD
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// answer: 1 = Yes, 0 = No, -1 = no answer.
handle_answer(integer answer)
{
    llListenRemove(g_menu_listener);

    if (answer == 1)
    {
        // One long value needs the room
        llSetMemoryLimit(65536);
        g_message_number = 0;
        g_keys_read = 0;
        g_animations_sent = 0;
        g_data = "";
        g_no_copy_animations = "";
        send_next();
    }
    else if (answer == -1)
    {
        send_to_other("ho_late");
        send_message(
            llGetOwner(),
            "No answer, so nothing was moved and this HUD stays in charge. To be asked again, click the new HUD, then Settings → Import."
        );
        set_step(STEP_IDLE, 0.0);
    }
    else if (g_is_import)
    {
        send_to_other("ho_no");
        send_message(llGetOwner(), "Nothing was moved.");
        set_step(STEP_IDLE, 0.0);
    }
    else if (llLinksetDataRead("$lock_status") == "1")
    {
        send_to_other("ho_off");
        send_message(
            llGetOwner(),
            "This HUD is locked, so the new one comes off. Answer Yes to move your settings, or unlock first to start fresh."
        );
        set_step(STEP_IDLE, 0.0);
    }
    else
    {
        send_to_other("ho_free");
        take_off_old_hud(FALSE);
    }
}

// First the settings, then the animations, then the end.
send_next()
{
    if (g_message_number == 0)
    {
        g_last_message = "ho_g|0";
    }
    else
    {
        integer key_count = llLinksetDataCountKeys();
        while ((llStringLength(g_data) < MAX_DATA_LENGTH) && (g_keys_read < key_count))
        {
            string data_key = llList2String(llLinksetDataListKeys(g_keys_read, 1), 0);
            ++g_keys_read;

            // The new HUD reads the restrictions from its own notecard
            if ((llSubStringIndex(data_key, "$rlv_def:") != 0) && (llSubStringIndex(data_key, "$ho_") != 0))
            {
                g_data += llEscapeURL(data_key) + "=" + llEscapeURL(llLinksetDataRead(data_key)) + "&";
            }
        }

        if (g_data != "")
        {
            g_last_message = "ho_d|" + (string)g_message_number + "|" +
                llGetSubString(g_data, 0, MAX_DATA_LENGTH - 1);
            g_data = llDeleteSubString(g_data, 0, MAX_DATA_LENGTH - 1);
        }
        else if (g_animations_sent < llGetInventoryNumber(INVENTORY_ANIMATION))
        {
            g_last_message = "ho_a|" + (string)g_message_number + "|" +
                llEscapeURL(llGetInventoryName(INVENTORY_ANIMATION, g_animations_sent));
            ++g_animations_sent;
        }
        else
        {
            g_last_message = "ho_e|" + (string)g_message_number;
        }
    }

    g_tries = 0;
    resend();
}

resend()
{
    send_to_other(g_last_message);
    ++g_tries;
    set_step(STEP_SEND, RESEND_INTERVAL);
}

// The collar goes to the new HUD, and this one is wiped, so there's never a second locked HUD.
take_off_old_hud(integer was_moved)
{
    set_step(STEP_IDLE, 0.0);
    llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, "pair|" + (string)g_other_hud);
    clear_restrictions();
    llLinksetDataReset();
    llLinksetDataWrite("$ho_leaving", "1");

    if (was_moved)
    {
        send_message(
            llGetOwner(), "Your settings moved to the new HUD. This one is blank now and can be deleted."
        );
    }
    else
    {
        send_message(llGetOwner(), "The new HUD starts fresh. This one is blank now and can be deleted.");
    }

    llRequestPermissions(llGetOwner(), PERMISSION_ATTACH);
}

// The new HUD never got ready.
keep_old_hud()
{
    set_step(STEP_IDLE, 0.0);
    send_message(
        llGetOwner(),
        "The new HUD stopped answering, so this one stays on. Take the new one off and Add it again to retry."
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
        llListen(HANDOVER_CHANNEL, "", NULL_KEY, "");
        start_handover();
    }

    attach(key id)
    {
        if (id)
        {
            start_handover();
        }
        else if (!llGetAttached())
        {
            // Taken off: next time it may be the only one
            g_old_may_be_late = FALSE;
            llLinksetDataDelete("$ho_beside");
            llLinksetDataDelete("$ho_worn");
        }
    }

    on_rez(integer start_number)
    {
        // Rezzed on the ground
        if (!llGetAttached()) start_handover();
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_menu_channel)
        {
            if (g_step == STEP_ASK) handle_answer(msg == "Yes");
            return;
        }

        list parts = llParseStringKeepNulls(msg, ["|"], []);
        string command = llList2String(parts, 0);
        integer number = (integer)llList2String(parts, 1);

        if (command == "ho_hello")
        {
            // A new HUD was worn. Forget one that's gone, and show the question again for the same one
            if ((g_step >= STEP_ASK) && !is_worn(g_other_hud)) set_step(STEP_IDLE, 0.0);
            if ((g_step == STEP_ASK) && (id == g_other_hud)) set_step(STEP_IDLE, 0.0);
            if ((g_step != STEP_IDLE) ||
                (llLinksetDataRead("$ho_done") != "1") ||
                !llGetAttached() ||
                !is_our_hud(id))
            {
                return;
            }

            g_other_hud = id;
            send_to_other("ho_wait");
            llListenRemove(g_menu_listener);
            g_menu_listener = llListen(g_menu_channel, "", llGetOwner(), "");
            g_is_import = (llList2String(parts, 2) == "import");
            string title = "▸ Update\n\nA new ";
            string what = " was worn. Move your settings to it?";
            string no_text = "the new HUD starts fresh, and this one is erased.";

            if (llLinksetDataRead("$lock_status") == "1")
            {
                no_text = "this HUD is locked, so the new one comes off.";
            }

            if (g_is_import)
            {
                title = "▸ Import\n\nYour other ";
                what = " asks for this HUD's settings. They replace everything on it. Move them?";
                no_text = "nothing changes.";
            }

            llDialog(
                llGetOwner(),
                "\n" + title + llLinksetDataRead("$item_name") + " HUD (" +
                    llGetSubString(llList2String(parts, 1), 0, 23) + ")" + what + "\n\n" +
                    "Yes: owners, lock, restrictions, leash, poses and the rest move over, then this HUD comes off.\n\n" +
                    "No: " + no_text,
                ["Yes", "No"],
                g_menu_channel
            );
            set_step(STEP_ASK, ANSWER_TIMEOUT);
        }
        else if ((command == "ho_wait") &&
            ((g_step == STEP_SEARCH) || ((g_step == STEP_WAIT_FOR_ANSWER) && (id == g_other_hud))) &&
            is_our_hud(id))
        {
            g_other_hud = id;

            if (llLinksetDataRead("$ho_done") == "")
            {
                // The old HUD is in charge, of the collar too
                llLinksetDataWrite("$ho_beside", "1");
                llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, "pair|" + (string)id);
            }

            set_step(STEP_WAIT_FOR_ANSWER, ANSWER_TIMEOUT + 30.0);
        }
        else if (id != g_other_hud)
        {
            return;
        }
        else if ((g_step == STEP_WAIT_FOR_ANSWER) && (command == "ho_free"))
        {
            if (llLinksetDataRead("$ho_half") == "")
            {
                finish_handover();
            }
            else
            {
                wipe_new_hud();
                restart_scripts(RESTART_ALONE);
            }
        }
        else if ((g_step == STEP_WAIT_FOR_ANSWER) && (command == "ho_off"))
        {
            take_off_new_hud();
        }
        else if ((g_step == STEP_WAIT_FOR_ANSWER) && (command == "ho_no"))
        {
            stay_beside();
        }
        else if ((g_step == STEP_WAIT_FOR_ANSWER) && (command == "ho_late"))
        {
            handle_no_answer();
        }
        else if ((g_step == STEP_WAIT_FOR_ANSWER) && (command == "ho_g"))
        {
            // Someone locked this HUD or got access since Import was pressed
            if ((llLinksetDataRead("$ho_done") == "1") &&
                ((llLinksetDataRead("$lock_status") == "1") || (llLinksetDataRead("$auth_users") != "")))
            {
                return;
            }

            // Reset the scripts now: an open menu could save its old settings over the new ones
            llLinksetDataWrite("$ho_half", "1");
            llLinksetDataWrite("$ho_restart", "1");
            control_scripts(SCRIPTS_RESET);
            llLinksetDataWrite("$ho_stopped", "1");
            g_tries = 0;
            set_step(STEP_PREPARE, 1.0);
        }
        else if ((g_step == STEP_RECEIVE) && (command == "ho_g"))
        {
            send_to_other("ho_ack|0|0");
            set_step(STEP_RECEIVE, RECEIVE_TIMEOUT);
        }
        else if ((g_step == STEP_RECEIVE) &&
            ((command == "ho_d") || (command == "ho_a") || (command == "ho_e")))
        {
            if (number > g_message_number) return;

            if (number == g_message_number)
            {
                ++g_message_number;

                if (command == "ho_d")
                {
                    g_data += llList2String(parts, 2);
                    save_data();
                }
            }

            // An old message again: only the answer got lost
            integer is_missing = 0;
            if (command == "ho_a")
            {
                is_missing = (llGetInventoryType(llUnescapeURL(llList2String(
                    parts, 2
                ))) != INVENTORY_ANIMATION);
            }

            send_to_other("ho_ack|" + (string)number + "|" + (string)is_missing);
            if (command == "ho_e") restart_scripts(RESTART_MOVED);
            else set_step(STEP_RECEIVE, RECEIVE_TIMEOUT);
        }
        else if ((command == "ho_e") && (g_step >= STEP_RESTART) && (g_step <= STEP_WAIT_FOR_OLD))
        {
            send_to_other("ho_ack|" + (string)number + "|0");
        }
        else if ((g_step == STEP_SEND) && (command == "ho_ack") && (number == g_message_number))
        {
            string sent_type = llGetSubString(g_last_message, 0, 4);
            if ((sent_type == "ho_a|") && (llList2String(parts, 2) == "1"))
            {
                // No-copy animations can't be given, so the wearer hears about those
                string animation = llGetInventoryName(INVENTORY_ANIMATION, g_animations_sent - 1);
                if (llGetInventoryPermMask(animation, MASK_OWNER) & PERM_COPY)
                {
                    llGiveInventory(g_other_hud, animation);
                }
                else if (llStringLength(g_no_copy_animations) < 700)
                {
                    g_no_copy_animations += "\n  " + animation;
                }
            }

            if (sent_type == "ho_e|")
            {
                if (g_no_copy_animations != "")
                {
                    send_message(
                        llGetOwner(),
                        "These animations are no-copy, so move them to the new HUD yourself:" +
                            g_no_copy_animations
                    );
                }

                g_tries = 0;
                set_step(STEP_WAIT_FOR_NEW, RESEND_INTERVAL);
            }
            else
            {
                ++g_message_number;
                send_next();
            }
        }
        else if ((g_step == STEP_WAIT_FOR_NEW) && (command == "ho_ready") && is_worn(g_other_hud))
        {
            take_off_old_hud(TRUE);
        }
    }

    timer()
    {
        llSetTimerEvent(0.0);

        if (g_step == STEP_START)
        {
            // Ask for an old HUD while the other scripts run
            llLinksetDataWrite("$ho_worn", (string)llGetKey());
            g_tries = 0;
            ask_for_old_hud();
            set_step(STEP_SEARCH, HELLO_INTERVAL);
        }
        else if (g_step == STEP_SEARCH)
        {
            integer max_tries = MAX_HELLO_TRIES;
            if (g_old_may_be_late) max_tries = MAX_LATE_TRIES;

            if (g_is_import && (g_tries >= MAX_HELLO_TRIES))
            {
                g_is_import = FALSE;
                send_message(
                    llGetOwner(),
                    "No other Aresia HUD answered. Wear the old one too (Add, not Wear), then press Import on the new one."
                );
            }

            if (g_tries < max_tries)
            {
                ask_for_old_hud();
                set_step(STEP_SEARCH, HELLO_INTERVAL);
            }
            else
            {
                handle_no_old_hud();
            }
        }
        else if (g_step == STEP_WAIT_FOR_ANSWER)
        {
            // The old HUD went quiet
            if (is_worn(g_other_hud)) handle_no_answer();
            else handle_no_old_hud();
        }
        else if (g_step == STEP_PREPARE)
        {
            // Stop the scripts first, then wipe
            if (++g_tries == 1)
            {
                control_scripts(SCRIPTS_STOP);
                set_step(STEP_PREPARE, 1.0);
            }
            else
            {
                wipe_new_hud();
                send_to_other("ho_ack|0|0");
                set_step(STEP_RECEIVE, RECEIVE_TIMEOUT);
            }
        }
        else if (g_step == STEP_RECEIVE)
        {
            // It went quiet while sending. If it's gone, start with what arrived
            if (is_worn(g_other_hud)) take_off_new_hud();
            else restart_scripts(RESTART_MOVED);
        }
        else if (g_step == STEP_BESIDE)
        {
            // Look three times: the old HUD may just be teleporting
            ++g_tries;
            if (is_worn(g_other_hud)) g_tries = 0;
            if (g_tries < 3) set_step(STEP_BESIDE, BESIDE_INTERVAL);
            else finish_handover();
        }
        else if (g_step == STEP_RESTART)
        {
            if (g_restart_type != RESTART_BESIDE) llLinksetDataDelete("$ho_beside");
            control_scripts(SCRIPTS_RESET);
            g_tries = 0;
            if (g_restart_type == RESTART_MOVED) set_step(STEP_WAIT_FOR_RLV, RLV_TIMEOUT);
            else set_step(STEP_WAIT_FOR_OLD, READY_INTERVAL);
        }
        else if (g_step == STEP_WAIT_FOR_RLV)
        {
            // Everything is on, the old HUD can go
            send_to_other("ho_ready");
            set_step(STEP_WAIT_FOR_OLD, READY_INTERVAL);
        }
        else if ((g_step == STEP_WAIT_FOR_OLD) && (g_restart_type == RESTART_BESIDE))
        {
            llLinksetDataDelete("$ho_half");
            llLinksetDataDelete("$ho_restart");
            stay_beside();
        }
        else if ((g_step == STEP_WAIT_FOR_OLD) && g_restart_type != RESTART_ALONE && is_worn(g_other_hud))
        {
            // The old HUD is still there: tell it again
            if (++g_tries < MAX_READY_TRIES)
            {
                send_to_other("ho_ready");
                set_step(STEP_WAIT_FOR_OLD, READY_INTERVAL);
            }
            else
            {
                take_off_new_hud();
            }
        }
        else if (g_step == STEP_WAIT_FOR_OLD)
        {
            finish_handover();
        }
        else if (g_step == STEP_ASK)
        {
            handle_answer(-1);
        }
        else if (g_step == STEP_SEND)
        {
            if (g_tries < MAX_SEND_TRIES) resend();
            else keep_old_hud();
        }
        else if (g_step == STEP_WAIT_FOR_NEW)
        {
            // A look without the new HUD counts for eight
            ++g_tries;
            if (!is_worn(g_other_hud)) g_tries += 7;
            if (g_tries < MAX_DONE_TRIES) set_step(STEP_WAIT_FOR_NEW, RESEND_INTERVAL);
            else keep_old_hud();
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        // RLV answered: give the restrictions a moment to go out
        if ((num == RLV_CHECKED) && (g_step == STEP_WAIT_FOR_RLV))
        {
            llSetTimerEvent(3.0);
        }
        else if (num == IMPORT_SETTINGS)
        {
            // Ask again, or start looking
            if (g_step == STEP_WAIT_FOR_ANSWER)
            {
                ask_for_old_hud();
            }
            else if ((g_step == STEP_IDLE) ||
                (g_step == STEP_BESIDE) ||
                (g_step == STEP_START) ||
                (g_step == STEP_SEARCH))
            {
                g_is_import = TRUE;
                if (g_step != STEP_START) g_tries = 0;
                set_step(STEP_SEARCH, 0.1);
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

    run_time_permissions(integer permissions)
    {
        if (permissions & PERMISSION_ATTACH) llDetachFromAvatar();
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER) llResetScript();
    }
}
