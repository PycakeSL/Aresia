// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  capture.lsl   (in-world name: "!capture")
//
//  Lets someone without access capture the wearer. The captor gets
//  trust access until the capture ends. Opened from Access → Capture.
//
//    Mode         Ask: the wearer decides. Risky: nobody asks.
//    Auto Lock    locks the collar when the capture starts.
//    Auto Leash   puts the leash in the captor's hand.
//    Helpless     the wearer can't use Run Away (they agree to it first).
//    Menu Block   the wearer can't open the collar menu while captured.
//
//  Ends with Release (captor), Run Away (wearer), Free (owner), or when
//  the captor is no longer on the access list.
//
//  Saved in linkset data:
//    $capture     on|mode|helpless|-|-|auto lock|auto leash|set by rank|menu block
//    $captured    captor|helpless now|since|helpless by captor|was locked|menu blocked
//    $capture_to  the owners who get reports
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer CAPTURE_LINK       = 8300;                 // opens this script's menu
float   CHECK_INTERVAL     = 5.0;                  // seconds between checks while captured or asking
integer QUESTION_TIMEOUT   = 60;                   // seconds the wearer has to answer
integer REFUSED_WAIT       = 120;                  // seconds before trying again after a no
integer RUN_AWAY_WAIT      = 600;                  // seconds before trying again after Run Away
integer MAX_WAITING_PEOPLE = 10;                   // people remembered for those waits
string  DEFAULT_SETTINGS   = "0|0|0|0|0|1|0|0|0";  // same order as $capture above
string  REPORT_NAME        = ":";                  // the name reports come from
string  HELP_NOTECARD      = "~Capture_Help";
integer EXTRA_MEMORY       = 4096;                 // bytes kept free on top of the Memory Limit setting

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_MENU      = 1000;      // opens the main menu
integer ACCESS_MENU    = 2000;      // opens the Access menu
integer CAPTURE_ACTION = 8301;      // "touch" from main.lsl; "trust+", "trust-", "block+", "block-", "lock", "unlock" from here
integer LEASH_SET      = 23274277;  // "captor|0|rank|0" leashes to them, "" lets go
integer MEMORY_REPORT  = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED     = 9991;      // settings.lsl says these to id
integer SAY_ERROR      = 9993;
integer SAY_CHAT       = 9995;
integer SAY_IM         = 9994;      // an IM to id: name + "\n" + text

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTING NUMBERS (their place in $capture)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer SETTING_ENABLED    = 0;
integer SETTING_MODE       = 1;  // "1" = Risky
integer SETTING_HELPLESS   = 2;
integer SETTING_AUTO_LOCK  = 5;
integer SETTING_AUTO_LEASH = 6;
integer SETTING_SET_BY     = 7;  // "2" = an owner, "0" = the wearer
integer SETTING_MENU_BLOCK = 8;

// Their place in $captured
integer INFO_CAPTOR          = 0;
integer INFO_HELPLESS        = 1;  // helpless now, for either reason
integer INFO_SINCE           = 2;  // unix time
integer INFO_CAPTOR_HELPLESS = 3;  // the captor asked for it
integer INFO_WAS_LOCKED      = 4;  // locked before the capture
integer INFO_MENU_BLOCKED    = 5;  // blocked by Menu Block

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG TEXT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
list YES_NO_BUTTONS = [
    "No", "--", "Help",
    "--", "--", "--",
    "--", "--", "--",
    "Yes", "--", "--"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;

// The question the wearer has open
string  g_question_type;     // "capture", "hcap" (captor wants Helpless), "hset" (the setting), "" = none
key     g_question_from;
integer g_question_expires;
integer g_question_channel;  // new for each question, so an old dialog can't answer
integer g_question_listener;
string  g_question_text;

list g_waiting_people;  // [person, unix time they may try again, ...]

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// A link that viewers show as the person's name.
string get_name_link(key person)
{
    return "secondlife:///app/agent/" + (string)person + "/about";
}

// 45 min, 3 h 12 min, 2 d 5 h.
string format_duration(integer minutes)
{
    if (minutes < 0) minutes = 0;

    if (minutes >= 1440)
    {
        return (string)(minutes / 1440) + " d " + (string)((minutes % 1440) / 60) + " h";
    }

    if (minutes >= 60) return (string)(minutes / 60) + " h " + (string)(minutes % 60) + " min";

    return (string)minutes + " min";
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS AND SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One part of $capture.
string get_setting(integer index)
{
    string saved = llLinksetDataRead("$capture");
    if (saved == "") saved = DEFAULT_SETTINGS;

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

save_setting(integer index, string value)
{
    string saved = llLinksetDataRead("$capture");
    if (saved == "") saved = DEFAULT_SETTINGS;
    llLinksetDataWrite(
        "$capture",
        llDumpList2String(
            llListReplaceList(llParseStringKeepNulls(saved, ["|"], []), [value], index, index), "|"
        )
    );
}

// One part of $captured. Always "" while nobody is captured.
string get_capture_info(integer index)
{
    return llList2String(llParseStringKeepNulls(llLinksetDataRead("$captured"), ["|"], []), index);
}

save_capture_info(string captor, string since, string captor_helpless, string locked, string blocked)
{
    llLinksetDataWrite(
        "$captured",
        llDumpList2String(
            [
                captor,
                (get_setting(SETTING_HELPLESS) == "1") || (captor_helpless == "1"),
                since,
                captor_helpless,
                locked,
                blocked
            ],
            "|"
        )
    );
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS CHECKS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// An owner other than the wearer.
integer is_owner(key id)
{
    return ((id != llGetOwner()) &&
        (llSubStringIndex("," + llLinksetDataRead("$auth_users") + ",", "," + (string)id + ",2,") != -1));
}

// Owners can always change Capture. The wearer can too, unless they are captured
// or locked, or an owner set it up.
integer can_change_settings(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if ((id == llGetOwner()) && (get_capture_info(INFO_CAPTOR) != "")) return FALSE;
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return TRUE;
    if (id != llGetOwner()) return FALSE;
    if ((llLinksetDataRead("$lock_status") == "1") &&
        ((llSubStringIndex(users, ",2,") != -1) ||
            ((llLinksetDataRead("$auth_public") == "1") && (llLinksetDataRead("$rank:lock") != ""))))
    {
        return FALSE;
    }

    return ((llSubStringIndex(users, ",2,") == -1) ||
        (get_setting(SETTING_SET_BY) != "2") ||
        (get_setting(SETTING_ENABLED) != "1"));
}

// TRUE when id may use the collar's menus.
integer has_access(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    string id_entry = "," + (string)id + ",";
    if ((id == llGetOwner()) ||
        (llSubStringIndex(users, id_entry + "2,") != -1) ||
        (llSubStringIndex(users, id_entry + "1,") != -1))
    {
        return TRUE;
    }

    if (llSubStringIndex(users, id_entry + "0,") != -1) return FALSE;

    return ((llLinksetDataRead("$auth_public") == "1") ||
        ((llLinksetDataRead("$auth_friends") == "1") && llIsFriend(id)) ||
        ((llLinksetDataRead("$auth_group") == "1") && llSameGroup(id)));
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CAPTURE WAITS AND REPORTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Seconds until this person may try to capture again (0 = now).
// add_seconds makes them wait that long from now.
integer get_wait_time(key person, integer add_seconds)
{
    integer time = llGetUnixTime();
    integer index = llListFindList(g_waiting_people, [person]);

    if (add_seconds)
    {
        if (index != -1) g_waiting_people = llDeleteSubList(g_waiting_people, index, index + 1);
        g_waiting_people += [person, time + add_seconds];
        if (llGetListLength(g_waiting_people) > 2 * MAX_WAITING_PEOPLE)
        {
            g_waiting_people = llDeleteSubList(g_waiting_people, 0, 1);
        }

        return add_seconds;
    }

    if (index == -1) return 0;
    time = llList2Integer(g_waiting_people, index + 1) - time;
    if (time < 0) time = 0;

    return time;
}

// IMs every owner who turned My Reports on.
send_report(string text)
{
    list receivers = llParseString2List(llLinksetDataRead("$capture_to"), [","], []);
    integer minutes = (integer)llGetWallclock() / 60;
    string msg = REPORT_NAME + "\n" + get_name_link(llGetOwner()) + " · " +
        llGetSubString((string)(100 + minutes / 60), 1, 2) + ":" +
        llGetSubString((string)(100 + minutes % 60), 1, 2) + " SLT Capture → " + text;
    integer old_count = llGetListLength(receivers);
    integer i;

    for (i = 0; i < llGetListLength(receivers); ++i)
    {
        key person = llList2Key(receivers, i);
        if (is_owner(person))
        {
            llMessageLinked(LINK_THIS, SAY_IM, msg, person);
        }
        else
        {
            // No longer an owner: take them off the list
            receivers = llDeleteSubList(receivers, i, i);
            --i;
        }
    }

    if (llGetListLength(receivers) != old_count)
    {
        llLinksetDataWrite("$capture_to", llDumpList2String(receivers, ","));
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// QUESTIONS TO THE WEARER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Opens a Yes / No dialog for the wearer. One question at a time.
ask_wearer(key person, string question_type, string details, string footer)
{
    llListenRemove(g_question_listener);
    g_question_channel = -1 - (integer)llFrand(2000000000.0);
    g_question_listener = llListen(g_question_channel, "", llGetOwner(), "");
    g_question_type = question_type;
    g_question_from = person;
    g_question_expires = llGetUnixTime() + QUESTION_TIMEOUT;
    g_question_text = "\n" + DIVIDER + "\n\n▸ " + details + "\n\n" + DIVIDER + "\n" + footer;
    llSetTimerEvent(CHECK_INTERVAL);
    llDialog(llGetOwner(), g_question_text, YES_NO_BUTTONS, g_question_channel);
}

// answer is "" when they didn't answer in time.
handle_wearer_answer(string answer)
{
    llListenRemove(g_question_listener);
    g_question_listener = 0;
    string question_type = g_question_type;
    key person = g_question_from;
    key wearer = llGetOwner();

    g_question_type = "";

    if (answer != "Yes")
    {
        if (question_type == "capture") get_wait_time(person, REFUSED_WAIT);
        string result = " said no.";
        if (answer == "") result = " didn't answer.";
        if (person != wearer) send_message(person, get_name_link(wearer) + result);
        if (question_type == "hset") open_dialog(person);
        return;
    }

    if (question_type == "capture")
    {
        // Check again: things may have changed while they decided
        string reason = "";
        if (get_setting(SETTING_ENABLED) != "1")
        {
            reason = "Capture is off.";
        }
        else if (get_capture_info(INFO_CAPTOR) != "")
        {
            reason = get_name_link(wearer) + " is already captured.";
        }
        else if (llSubStringIndex(
            "," + llLinksetDataRead("$auth_users") + ",", "," + (string)person + ","
        ) != -1)
        {
            reason = "You're already on their access list.";
        }
        else if (llLinksetDataRead("$leash_holder") != "")
        {
            reason = "Someone else holds their leash.";
        }

        if (reason != "") llMessageLinked(LINK_THIS, SAY_DENIED, reason, person);
        else if (llGetAgentSize(person) != ZERO_VECTOR) start_capture(person);
    }
    else if (question_type == "hcap")
    {
        // The captor asked for Helpless, for this capture only
        if (get_capture_info(INFO_CAPTOR) == (string)person)
        {
            save_capture_info(
                get_capture_info(INFO_CAPTOR),
                get_capture_info(INFO_SINCE),
                "1",
                get_capture_info(INFO_WAS_LOCKED),
                get_capture_info(INFO_MENU_BLOCKED)
            );
            send_message(person, get_name_link(wearer) + " is helpless now and can't run away from you.");
            send_message(
                llGetOwner(), "You're helpless now: you can't run away from " + get_name_link(person) + "."
            );
            send_report("Helpless, asked by their captor");
        }
    }
    else if (can_change_settings(person))
    {
        // The Helpless setting
        save_setting(SETTING_HELPLESS, "1");
        save_setting(SETTING_SET_BY, (string)(2 * (person != wearer)));

        if (get_capture_info(INFO_CAPTOR) != "")
        {
            save_capture_info(
                get_capture_info(INFO_CAPTOR),
                get_capture_info(INFO_SINCE),
                get_capture_info(INFO_CAPTOR_HELPLESS),
                get_capture_info(INFO_WAS_LOCKED),
                get_capture_info(INFO_MENU_BLOCKED)
            );
        }

        send_message(llGetOwner(), "Helpless is on: once captured, you can't run away.");
        if (person != wearer) send_message(person, "Helpless is on.");
        send_report("Helpless turned on by " + get_name_link(person));
    }

    if (question_type == "hset") open_dialog(person);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CAPTURE LOGIC
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

start_capture(key captor)
{
    key wearer = llGetOwner();
    llMessageLinked(LINK_THIS, CAPTURE_ACTION, "trust+", captor);

    // Menu Block: only if the wearer isn't on the access list themselves
    string block_menu = (string)(
        (get_setting(SETTING_MENU_BLOCK) == "1") &&
            (llSubStringIndex("," + llLinksetDataRead("$auth_users") + ",", "," + (string)wearer + ",") == -1)
    );
    save_capture_info(
        (string)captor,
        (string)llGetUnixTime(),
        "0",
        (string)(llLinksetDataRead("$lock_status") == "1"),
        block_menu
    );
    if (block_menu == "1") llMessageLinked(LINK_THIS, CAPTURE_ACTION, "block+", wearer);
    llSetTimerEvent(CHECK_INTERVAL);
    string extras = "";
    if ((get_setting(SETTING_AUTO_LOCK) == "1") &&
        (llLinksetDataRead("$lock_status") != "1") &&
        (llLinksetDataRead("$welded") != "1"))
    {
        llMessageLinked(LINK_THIS, CAPTURE_ACTION, "lock", captor);
        extras += " Their collar is locked.";
    }

    if ((get_setting(SETTING_AUTO_LEASH) == "1") && (llLinksetDataRead("$leash_now") == ""))
    {
        llMessageLinked(LINK_THIS, LEASH_SET, (string)captor + "|0|1|0", captor);
        extras += " You hold their leash.";
    }

    send_message(
        captor,
        "You captured " + get_name_link(wearer) + "." + extras +
            " You have trust access to their collar until the capture ends. Access → Capture releases them."
    );
    string helpless_text = "";
    if (get_capture_info(INFO_HELPLESS) == "1")
    {
        helpless_text = " You're helpless and can't run away.";
    }

    send_message(llGetOwner(), get_name_link(captor) + " captured you." + helpless_text);
    send_report("captured by " + get_name_link(captor));
}

// Takes off what the capture put on. wait_seconds keeps the captor from trying again.
end_capture(string reason, string wearer_text, integer wait_seconds)
{
    key captor = (key)get_capture_info(INFO_CAPTOR);
    key wearer = llGetOwner();

    if (get_capture_info(INFO_WAS_LOCKED) != "1")
    {
        llMessageLinked(LINK_THIS, CAPTURE_ACTION, "unlock", captor);
    }

    if (get_capture_info(INFO_MENU_BLOCKED) == "1")
    {
        llMessageLinked(LINK_THIS, CAPTURE_ACTION, "block-", wearer);
    }

    if (llLinksetDataRead("$leash_holder") == (string)captor)
    {
        // A captor who became an owner keeps the leash, at an owner's rank
        if (!is_owner(captor))
        {
            llMessageLinked(LINK_THIS, LEASH_SET, "", captor);
        }
        else if (llList2String(llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []), 4) != "1")
        {
            llMessageLinked(LINK_THIS, LEASH_SET, (string)captor + "|0|2|0", captor);
        }
    }

    llLinksetDataDelete("$captured");
    llMessageLinked(LINK_THIS, CAPTURE_ACTION, "trust-", captor);

    string wait_text = "";
    if (wait_seconds)
    {
        wait_text = "; you can try again in " + format_duration(get_wait_time(captor, wait_seconds) / 60);
    }

    send_message(llGetOwner(), wearer_text);
    llMessageLinked(
        LINK_THIS,
        SAY_IM,
        REPORT_NAME + "\nYour capture of " + get_name_link(wearer) + " is over (" + reason + wait_text + ").",
        captor
    );
    send_report("the capture by " + get_name_link(captor) + " is over (" + reason + ")");
}

// Changes a setting. An empty value switches it to the other way.
// FALSE when it was refused or isn't a setting.
integer change_setting(key id, string setting, string value)
{
    integer index = llListFindList(
        ["enable", "mode", "helpless", "-", "-", "autolock", "autoleash", "-", "menublock"], [setting]
    );
    if (index == -1) return FALSE;

    if (!can_change_settings(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Capture.", id);
        return FALSE;
    }

    if (value == "") value = (string)(get_setting(index) != "1");

    // Helpless has to be accepted by the wearer first
    if ((index == SETTING_HELPLESS) && (value == "1"))
    {
        string question = "Allow Helpless?";
        if (id == llGetOwner()) question = "Turn on Helpless?";
        string busy_text = "The wearer is answering something else. Try again in a moment.";
        if (id == llGetOwner())
        {
            busy_text = "You're already being asked something. Answer it, or try again in a moment.";
        }

        if (g_question_type != "")
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, busy_text, id);
        }
        else
        {
            ask_wearer(
                id,
                "hset",
                "Capture → Helpless\n\n▸ Asked by → " +
                    llList2String([get_name_link(id), "You"], id == llGetOwner()),
                question +
                    " Once captured, you can't run away. Only your captor or an owner can end a capture then."
            );
            if (id != llGetOwner()) send_message(id, "Asking the wearer…");
        }

        return FALSE;
    }

    save_setting(index, value);
    save_setting(SETTING_SET_BY, (string)(2 * (id != llGetOwner())));

    if (index == SETTING_HELPLESS)
    {
        if (get_capture_info(INFO_CAPTOR) != "")
        {
            save_capture_info(
                get_capture_info(INFO_CAPTOR),
                get_capture_info(INFO_SINCE),
                get_capture_info(INFO_CAPTOR_HELPLESS),
                get_capture_info(INFO_WAS_LOCKED),
                get_capture_info(INFO_MENU_BLOCKED)
            );
        }

        send_report("Helpless turned off by " + get_name_link(id));
    }
    else if (!index)
    {
        send_report("turned " + llList2String(["off", "on"], value == "1") + " by " + get_name_link(id));
    }

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The captor and the captured wearer get their own menu, everyone else the settings.
open_dialog(key id)
{
    key wearer = llGetOwner();
    string captor = get_capture_info(INFO_CAPTOR);
    string description = "\n" + DIVIDER + "\n\n▸ Access → Capture\n\n";
    string footer = "Choose what to change.";
    list buttons = [
        "Back", "--", "Help",
        "--", "--", "--",
        "--", "--", "--",
        "--", "--", "--"
    ];
    integer minutes = (llGetUnixTime() - (integer)get_capture_info(INFO_SINCE)) / 60;

    if ((captor != "") && ((id == wearer) || ((string)id == captor)))
    {
        if (id == wearer) description += "▸ Captured by " + get_name_link((key)captor);
        else description += "▸ Your captive → " + get_name_link(wearer);
        description += "\n  ↳ For → " + format_duration(minutes) +
            "\n  ↳ Helpless → " + llList2String(["✕", "✔"], get_capture_info(INFO_HELPLESS) == "1");

        if (id != wearer)
        {
            footer = "Release lets them go. Helpless asks them to give up running away.";
            buttons = llListReplaceList(buttons, ["Release", "Helpless"], 6, 7);
        }
        else if (get_capture_info(INFO_HELPLESS) == "1")
        {
            footer = "You're helpless: you can't run away.";
        }
        else
        {
            footer = "Run Away ends the capture.";
            buttons = llListReplaceList(buttons, ["Run Away"], 6, 6);
        }
    }
    else
    {
        string status = llList2String(["Off", "On"], get_setting(SETTING_ENABLED) == "1");
        if (captor != "") status = "captured by " + get_name_link((key)captor);
        description += "▸ Status → " + status;

        if (captor == "")
        {
            description += "\n  ↳ Mode → " +
                llList2String(["Ask", "Risky"], get_setting(SETTING_MODE) == "1");
        }

        description += "\n  ↳ Helpless → " +
            llList2String(["✕", "✔"], get_setting(SETTING_HELPLESS) == "1") +
            "\n  ↳ Menu Block → " + llList2String(["✕", "✔"], get_setting(SETTING_MENU_BLOCK) == "1") +
            "\n  ↳ Auto Lock → " + llList2String(["✕", "✔"], get_setting(SETTING_AUTO_LOCK) == "1") +
            "\n  ↳ Auto Leash → " + llList2String(["✕", "✔"], get_setting(SETTING_AUTO_LEASH) == "1");

        if (can_change_settings(id))
        {
            string free_button = "--";
            if ((captor != "") && is_owner(id)) free_button = "Free";
            buttons = [
                "Back", "My Reports", "Help",
                "--", free_button, llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1"),
                "Auto Lock", "Auto Leash", "Menu Block",
                "Mode", "Helpless", "--"
            ];
        }
        else
        {
            footer = "Only an owner can change Capture.";
        }

        if (!is_owner(id))
        {
            buttons = llListReplaceList(buttons, ["--"], 1, 1);
        }
        else
        {
            description += "\n▸ My Reports → " +
                llList2String(
                    ["✕", "✔"],
                    llSubStringIndex(
                        "," + llLinksetDataRead("$capture_to") + ",", "," + (string)id + ","
                    ) != -1
                );
        }
    }

    llDialog(id, description + "\n\n" + DIVIDER + "\n" + footer, buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MENU HANDLER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// no_menu is TRUE for chat commands: the menu isn't opened after it.
handle_button(key id, string msg, integer no_menu)
{
    string captor = get_capture_info(INFO_CAPTOR);
    key wearer = llGetOwner();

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

        if (!has_access(id)) return;
    }
    else if (msg == "Cancel")
    {
        return;
    }
    else if (msg == "Capture")
    {
        // The offer's button. Check again: the offer may be an old one
        string reason = "";
        integer wait_left = get_wait_time(id, 0);

        if (get_setting(SETTING_ENABLED) != "1")
        {
            reason = "Capture is off.";
        }
        else if (captor != "")
        {
            reason = get_name_link(wearer) + " is already captured.";
        }
        else if ((id == wearer) ||
            (llSubStringIndex("," + llLinksetDataRead("$auth_users") + ",", "," + (string)id + ",") != -1))
        {
            reason = "You're already on their access list.";
        }
        else if (wait_left)
        {
            reason = "You can try again in " + format_duration(wait_left / 60 + 1) + ".";
        }
        else if (llLinksetDataRead("$leash_holder") != "")
        {
            reason = "Someone else holds their leash.";
        }
        else if (get_setting(SETTING_MODE) == "1")
        {
            start_capture(id);
        }
        else if (g_question_type != "")
        {
            reason = "They're answering something else. Try again in a moment.";
        }
        else
        {
            ask_wearer(
                id,
                "capture",
                "Capture\n\n▸ Captor → " + get_name_link(id) +
                    "\n  ↳ Auto Lock → " +
                    llList2String(["✕", "✔"], get_setting(SETTING_AUTO_LOCK) == "1") +
                    "\n  ↳ Auto Leash → " +
                    llList2String(["✕", "✔"], get_setting(SETTING_AUTO_LEASH) == "1") +
                    "\n  ↳ Menu Block → " +
                    llList2String(["✕", "✔"], get_setting(SETTING_MENU_BLOCK) == "1") +
                    "\n  ↳ Helpless → " + llList2String(["✕", "✔"], get_setting(SETTING_HELPLESS) == "1"),
                "Let them capture you? They'd get trust access to your " +
                    llLinksetDataRead("$item_name") + " until it ends."
            );
            send_message(id, "Asking " + get_name_link(wearer) + "…");
        }

        if (reason != "") llMessageLinked(LINK_THIS, SAY_DENIED, reason, id);
        return;
    }
    else if (!has_access(id))
    {
        if (msg != "--")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
        }

        return;
    }
    else if (msg == "Back")
    {
        // Owners and the wearer go back to Access, a captor or captive to the main menu
        if (((id == wearer) && (captor == "")) || is_owner(id))
        {
            llMessageLinked(LINK_THIS, ACCESS_MENU, "", id);
        }
        else
        {
            llMessageLinked(LINK_THIS, MAIN_MENU, "", id);
        }

        return;
    }
    else if (msg == "Run Away")
    {
        if ((id != wearer) || (captor == ""))
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "You aren't captured.", id);
        }
        else if (get_capture_info(INFO_HELPLESS) == "1")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "You're helpless, so you can't run away.", id);
        }
        else
        {
            end_capture(
                "ran away",
                "You ran away from " + get_name_link((key)captor) + ". The capture is over.",
                RUN_AWAY_WAIT
            );
            return;
        }
    }
    else if (msg == "Release")
    {
        if (id == wearer)
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Only your captor can release you.", id);
        }
        else if ((captor == "") || ((string)id != captor))
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "You haven't captured them.", id);
        }
        else
        {
            end_capture(
                "released by " + get_name_link(id),
                get_name_link(id) + " released you. The capture is over.",
                0
            );
            return;
        }
    }
    else if (msg == "Free")
    {
        string whom = llList2String(["them", "you"], id == wearer);
        string freed_text = get_name_link(id) + " freed you.";
        if (id == wearer) freed_text = "You freed yourself.";

        if (captor == "")
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, "Nobody has captured " + whom + ".", id);
        }
        else if (!is_owner(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can free " + whom + ".", id);
        }
        else
        {
            end_capture("freed by " + get_name_link(id), freed_text + " The capture is over.", 0);
        }
    }
    else if ((msg == "Helpless") && (captor != "") && ((string)id == captor))
    {
        // The captor turns their own Helpless off, or asks the wearer for it
        if (get_capture_info(INFO_CAPTOR_HELPLESS) == "1")
        {
            save_capture_info(
                captor,
                get_capture_info(INFO_SINCE),
                "0",
                get_capture_info(INFO_WAS_LOCKED),
                get_capture_info(INFO_MENU_BLOCKED)
            );
            send_message(id, "Helpless is off.");

            if (get_capture_info(INFO_HELPLESS) != "1")
            {
                send_message(
                    llGetOwner(), get_name_link(id) + " turned Helpless off. You can run away again."
                );
            }
        }
        else if (get_capture_info(INFO_HELPLESS) == "1")
        {
            llMessageLinked(LINK_THIS, SAY_ERROR, get_name_link(wearer) + " is already helpless.", id);
        }
        else if (g_question_type != "")
        {
            llMessageLinked(
                LINK_THIS,
                SAY_ERROR,
                get_name_link(wearer) + " is answering something else. Try again in a moment.",
                id
            );
        }
        else
        {
            ask_wearer(
                id,
                "hcap",
                "Capture → Helpless\n\n▸ Captor → " + get_name_link(id),
                "Let them make you helpless? You won't be able to run away from them until this capture ends."
            );
            send_message(id, "Asking " + get_name_link(wearer) + "…");
        }
    }
    else if ((msg == "My Reports") && is_owner(id))
    {
        list receivers = llParseString2List(llLinksetDataRead("$capture_to"), [","], []);
        integer index = llListFindList(receivers, [(string)id]);
        if (index == -1) receivers += [(string)id];
        else receivers = llDeleteSubList(receivers, index, index);
        llLinksetDataWrite("$capture_to", llDumpList2String(receivers, ","));
    }
    else if (msg != "--")
    {
        if (msg == "Enable")
        {
            change_setting(id, "enable", "1");
        }
        else if (msg == "Disable")
        {
            change_setting(id, "enable", "0");
        }
        else
        {
            integer setting_index = llListFindList(
                ["Mode", "Helpless", "Auto Lock", "Auto Leash", "Menu Block"], [msg]
            );
            if (setting_index != -1)
            {
                change_setting(
                    id,
                    llList2String(["mode", "helpless", "autolock", "autoleash", "menublock"], setting_index),
                    ""
                );
            }

            // The wearer was asked first: the menu opens once they answered
            if ((g_question_type == "hset") && (g_question_from == id)) return;
        }
    }

    if (!no_menu) open_dialog(id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        llListen(g_menu_channel, "", NULL_KEY, "");

        // Remove what the old plugin version saved
        llLinksetDataDelete("plugin_capture");
        llLinksetDataDelete("plugin_capture_channel");
        if (get_capture_info(INFO_CAPTOR) != "") llSetTimerEvent(CHECK_INTERVAL);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without a capture
            llLinksetDataDeleteFound("^\\$captur", "");
            llResetScript();
        }
    }

    timer()
    {
        integer now = llGetUnixTime();
        if ((g_question_type != "") && (now >= g_question_expires)) handle_wearer_answer("");
        string captor = get_capture_info(INFO_CAPTOR);
        if ((captor != "") && llGetAttached())
        {
            integer start_time = (integer)get_capture_info(INFO_SINCE);

            // The captor lost their access (not in the first seconds, while it's being added)
            string users = "," + llLinksetDataRead("$auth_users") + ",";
            if ((now > start_time + 10) && (llSubStringIndex(users, "," + captor + ",1,") == -1))
            {
                // They became an owner
                if (llSubStringIndex(users, "," + captor + ",2,") != -1)
                {
                    end_capture(
                        "the captor became an Owner",
                        get_name_link((key)captor) + " is an Owner now. The capture is over.",
                        0
                    );
                }
                else
                {
                    end_capture(
                        "the captor left the access list",
                        get_name_link((key)captor) +
                            " is no longer on your access list. The capture is over.",
                        0
                    );
                }
            }
        }

        if ((get_capture_info(INFO_CAPTOR) == "") && (g_question_type == "")) llSetTimerEvent(0.0);
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_question_channel)
        {
            if (g_question_type == "") return;

            // Help and blank buttons keep the question open
            if ((msg == "Help") || (msg == "--"))
            {
                if (msg == "Help") handle_button(id, "Help", TRUE);
                llDialog(id, g_question_text, YES_NO_BUTTONS, g_question_channel);
            }
            else
            {
                handle_wearer_answer(msg);
            }

            return;
        }

        handle_button(id, msg, FALSE);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == CAPTURE_LINK)
        {
            string command = llToLower(llList2String(llParseString2List(str, [" "], []), 0));
            if ((command == "on") || (command == "off"))
            {
                if (change_setting(id, "enable", (string)(command == "on")))
                {
                    send_message(id, "Capture → " + command);
                }
            }
            else if (command == "runaway")
            {
                handle_button(id, "Run Away", TRUE);
            }
            else if (command == "release")
            {
                handle_button(id, "Release", TRUE);
            }
            else if (command == "free")
            {
                handle_button(id, "Free", TRUE);
            }
            else
            {
                open_dialog(id);
            }
        }
        else if ((num == CAPTURE_ACTION) && (str == "touch"))
        {
            // Someone without access touched the collar: offer the capture, or say no
            key wearer = llGetOwner();
            if (get_setting(SETTING_ENABLED) != "1")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
            }
            else if (get_capture_info(INFO_CAPTOR) != "")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, get_name_link(wearer) + " is already captured.", id);
            }
            else
            {
                llDialog(
                    id,
                    "\n" + DIVIDER + "\n\n▸ Capture\n\n▸ Wearer → " + get_name_link(wearer) +
                        "\n  ↳ Mode → " +
                        llList2String(
                            ["Ask: they decide", "Risky: no asking"], get_setting(SETTING_MODE) == "1"
                        ) +
                        "\n  ↳ Helpless → " +
                        llList2String(["✕", "✔"], get_setting(SETTING_HELPLESS) == "1") +
                        "\n\n" + DIVIDER +
                        "\nCapture them? You'll have trust access to their collar until it ends.",
                    [
                        "Cancel", "--", "Help",
                        "--", "--", "--",
                        "--", "--", "--",
                        "Capture", "--", "--"
                    ],
                    g_menu_channel
                );
            }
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
}
