// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  timer.lsl   (in-world name: "*timer")
//
//  A lockdown for a set time. Start locks the collar and puts the chosen
//  restrictions on. When the time is up everything comes off again (a lock
//  that was there before stays).
//
//    Time          how long it lasts.
//    Restrictions  opens RLV → Restrictions to choose them.
//    Sit Lock      keeps the wearer on what they sit on, or on the ground.
//    Hide Time     the wearer doesn't see how much time is left.
//    Random        the real time is somewhere from half to the full time.
//    Online Only   the time only counts while the wearer is online.
//    Add Time      more time while it runs. An owner can take time off too.
//    Release       an owner ends it early. The wearer never can.
//
//  Chat: timer start | release | add | time | sit | hide | random | online
//
//  Saved in linkset data:
//    $timer           minutes|-|sit lock|hide time|random|online only
//    $timer_now       end|last seen|start|locked the collar|seat|rank (while it runs)
//    $timer_to        the owners who get reports
//    $rlv_set:timer   the chosen restrictions
//    $rlv_cmds:timer  their RLV commands (made by rlv_restrict.lsl)
//    rlv_req:timer    those commands, while it runs
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME      = "Timer";                        // the button on the Plugins page
integer TIMER_LINK       = 8600;                           // this plugin's link number
float   CHECK_INTERVAL   = 5.0;                            // seconds between checks
list    TIME_BUTTONS     = [30, 60, 120, 240, 480, 1440];  // minutes, 6 at most
list    ADD_TIME_BUTTONS = [15, 30, 60, 120, 240, 480];    // minutes, 6 at most
integer MAX_MINUTES      = 10080;                          // longest lockdown (7 days)
list    WARN_MINUTES     = [15, 5, 1];                     // the wearer is told when this many minutes are left
integer SIT_RETRY        = 15;                             // seconds between tries to sit them back down
integer LOGIN_WAIT       = 40;                             // longest wait for the RLV check after a login
string  DEFAULT_SETTINGS = "60||0|0|0|0";                  // same order as $timer above
string  REPORT_NAME      = ":";                            // the name reports come from
string  HELP_NOTECARD    = "~Timer_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_MENU                 = 1000;      // opens the main menu
integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer RLV_RESTRICTIONS_MENU     = 3001;      // "for:timer" lets you choose the restrictions there
integer RLV_CHECKED               = 3004;      // the RLV check is done
integer CHAT_COMMAND              = 7000;      // "plugins" opens the Plugins page
integer CAPTURE_ACTION            = 8301;      // main.lsl: "lock:rank" and "unlock:rank" without a message
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer SAY_IM                    = 9994;      // an IM to id: name + "\n" + text
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$timer";
string DATA_LOCKDOWN = "$timer_now";  // only there while a lockdown runs

// Their place in $timer
integer SETTING_MINUTES     = 0;
integer SETTING_SIT_LOCK    = 2;
integer SETTING_HIDE_TIME   = 3;
integer SETTING_RANDOM      = 4;
integer SETTING_ONLINE_ONLY = 5;

// Their place in $timer_now
integer LOCKDOWN_END       = 0;  // unix time
integer LOCKDOWN_LAST_SEEN = 1;
integer LOCKDOWN_START     = 2;
integer LOCKDOWN_LOCKED    = 3;  // "1" = the Timer locked the collar
integer LOCKDOWN_SEAT      = 4;  // an object's key, "ground", or "" = none
integer LOCKDOWN_RANK      = 5;  // the rank of who started it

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

integer STAGE_MAIN     = 0;
integer STAGE_TIME     = 1;
integer STAGE_ADD_TIME = 3;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;    // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
integer g_sit_ready_time;  // Sit Lock waits until then after a login
integer g_next_sit_time;
integer g_last_warning;    // the minutes last said

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// 45 s, 12 min, 3 h 12 min, 2 d 5 h.
string format_seconds(integer seconds)
{
    integer minutes = seconds / 60;
    if (seconds < 60) return (string)seconds + " s";

    if (minutes >= 1440)
    {
        return (string)(minutes / 1440) + " d" +
            llList2String(["", " " + (string)((minutes % 1440) / 60) + " h"], (minutes % 1440) >= 60);
    }

    if (minutes < 60) return (string)minutes + " min";
    if (minutes % 60) return (string)(minutes / 60) + " h " + (string)(minutes % 60) + " min";

    return (string)(minutes / 60) + " h";
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// IMs every owner who turned My Reports on.
send_report(string text)
{
    list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
    string receivers = "," + llLinksetDataRead("$timer_to") + ",";
    integer minutes = (integer)llGetWallclock() / 60;
    string msg = REPORT_NAME + "\n" + NAME_LINK + (string)llGetOwner() + "/about · " +
        llGetSubString((string)(100 + minutes / 60), 1, 2) + ":" +
        llGetSubString((string)(100 + minutes % 60), 1, 2) + " SLT Timer → " + text;
    integer i;

    for (i = 1; i < llGetListLength(users); i += 2)
    {
        string person = llList2String(users, i - 1);
        if ((llList2String(users, i) == "2") &&
            (person != (string)llGetOwner()) &&
            (llSubStringIndex(receivers, "," + person + ",") != -1))
        {
            llMessageLinked(LINK_THIS, SAY_IM, msg, (key)person);
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS AND ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One part of $timer or $timer_now.
string get_value(string data_key, integer index)
{
    string saved = llLinksetDataRead(data_key);
    if (saved == "") saved = llList2String([DEFAULT_SETTINGS, "|||||"], data_key == DATA_LOCKDOWN);

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

// Never use it on $timer_now while no lockdown runs: that would start one.
save_value(string data_key, integer index, string value)
{
    string saved = llLinksetDataRead(data_key);
    if (saved == "") saved = llList2String([DEFAULT_SETTINGS, "|||||"], data_key == DATA_LOCKDOWN);
    llLinksetDataWrite(
        data_key,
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

// The wearer can only change it while it's stopped, owners always.
integer can_change_settings(key id)
{
    if (id == llGetOwner()) return (llLinksetDataRead(DATA_LOCKDOWN) == "");
    return (get_access_level(id) == 2);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LOCKDOWN
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Puts the restrictions on while the lockdown runs, and takes them off after it.
update_rlv_lock()
{
    string wanted = "";
    if (llLinksetDataRead(DATA_LOCKDOWN) != "")
    {
        wanted = llLinksetDataRead("$rlv_cmds:timer");
        if (get_value(DATA_LOCKDOWN, LOCKDOWN_SEAT) != "") wanted += ",unsit";
        if (llGetSubString(wanted, 0, 0) == ",") wanted = llDeleteSubString(wanted, 0, 0);
    }

    if (llLinksetDataRead("rlv_req:timer") != wanted)
    {
        if (wanted == "") llLinksetDataDelete("rlv_req:timer");
        else llLinksetDataWrite("rlv_req:timer", wanted);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

end_lockdown(string reason)
{
    if (get_value(DATA_LOCKDOWN, LOCKDOWN_LOCKED) == "1")
    {
        llMessageLinked(
            LINK_THIS, CAPTURE_ACTION, "unlock:" + get_value(DATA_LOCKDOWN, LOCKDOWN_RANK), llGetOwner()
        );
    }

    reason = "over after " +
        format_seconds(llGetUnixTime() - (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_START)) + ": " +
        reason;
    llLinksetDataDelete(DATA_LOCKDOWN);
    update_rlv_lock();
    send_message(llGetOwner(), "Your lockdown is over.");
    send_report(reason);
}

// Used by the buttons and the chat commands. FALSE when it was refused or not understood.
integer change_setting(key id, string setting, string value)
{
    integer now = llGetUnixTime();

    // Read a time like "90", "2h", "1h30", "2d" or "-30"
    integer minutes;
    integer number;
    integer i;
    list parts = llParseString2List(llToLower(value), [" ", "-"], ["d", "h", "m", "s"]);

    for (i = 0; i < llGetListLength(parts); ++i)
    {
        integer unit = llListFindList(["d", "h", "m", "s"], llList2List(parts, i, i));
        if (unit == -1)
        {
            number = (integer)llList2String(parts, i);
        }
        else
        {
            minutes += number * llList2Integer([86400, 3600, 60, 1], unit);
            number = 0;
        }
    }

    minutes = (minutes + 60 * number) / 60;
    if (llGetSubString(llStringTrim(value, STRING_TRIM), 0, 0) == "-") minutes = -minutes;
    string error_text = "";
    string person = NAME_LINK + (string)id + "/about";

    if ((setting == "add") || (setting == "release"))
    {
        // Add Time is for owners and the wearer, Release only for owners
        if ((id == llGetOwner()) || (get_access_level(id) != 2))
        {
            if (setting == "release") error_text = "Only an owner can end the lockdown early.";
            else if (id != llGetOwner()) error_text = "Only owners and the wearer can add time.";
        }

        if (error_text != "")
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, error_text, id);
            return FALSE;
        }

        integer new_end = (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END) + 60 * minutes;
        if (llLinksetDataRead(DATA_LOCKDOWN) == "")
        {
            error_text = "No lockdown is running.";
        }
        else if (setting == "release")
        {
            end_lockdown("released by " + person);
        }
        else if (!minutes)
        {
            error_text = "Give a time, like 30, 2h or 1h30.";
        }
        else if ((minutes < 0) && (id == llGetOwner()))
        {
            error_text = "You can only add time.";
        }
        else if (new_end - now > 60 * MAX_MINUTES)
        {
            error_text = "That's more than the " + format_seconds(60 * MAX_MINUTES) + " left.";
        }
        else
        {
            save_value(DATA_LOCKDOWN, LOCKDOWN_END, (string)new_end);
            g_last_warning = 0;
            string report_text = format_seconds(60 * llAbs(minutes)) +
                llList2String([" taken off", " added"], minutes > 0) + " by " + person;
            if (id == llGetOwner()) person = "You";
            send_message(
                llGetOwner(),
                person +
                    llList2String(
                        [
                            " took " + format_seconds(60 * llAbs(minutes)) + " off",
                            " added " + format_seconds(60 * llAbs(minutes)) + " to"
                        ],
                        minutes > 0
                    ) + " your lockdown."
            );
            send_report(report_text);
        }

        if (error_text == "") return TRUE;
        llMessageLinked(LINK_THIS, SAY_ERROR, error_text, id);
        return FALSE;
    }

    if (!can_change_settings(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Timer.", id);
        return FALSE;
    }

    if (setting == "start")
    {
        if (llLinksetDataRead(DATA_LOCKDOWN) != "")
        {
            error_text = "It's running already.";
        }
        else if ((minutes < 0) || (minutes > MAX_MINUTES))
        {
            error_text = "Give a time from 1 min to " + format_seconds(60 * MAX_MINUTES) +
                " (like 45, 2h or 1h30).";
        }
        else
        {
            // "timer start 2h" saves the time too. Random: from half to the full time
            if (minutes) save_value(DATA_SETTINGS, SETTING_MINUTES, (string)minutes);
            integer seconds = 60 * (integer)get_value(DATA_SETTINGS, SETTING_MINUTES);
            string duration_text = format_seconds(seconds);

            if (get_value(DATA_SETTINGS, SETTING_RANDOM) == "1")
            {
                seconds = seconds / 2 + (integer)llFrand(seconds / 2);
                duration_text = format_seconds(seconds) + " (random, up to " + duration_text + ")";
            }

            string rank = "0";
            if (id != llGetOwner()) rank = "2";

            // Lock the collar if it isn't locked. Then the end takes that lock off again
            integer lock_now = (llLinksetDataRead("$lock_status") != "1");
            if (lock_now) llMessageLinked(LINK_THIS, CAPTURE_ACTION, "lock:" + rank, id);
            llLinksetDataWrite(
                DATA_LOCKDOWN,
                (string)(now + seconds) + "|" + (string)now + "|" + (string)now + "|" +
                    llList2String(["", "1"], lock_now) + "||" + rank
            );
            g_last_warning = 0;
            string details = (string)llGetListLength(llParseString2List(
                llLinksetDataRead("$rlv_cmds:timer"), [","], []
            )) + " restrictions";
            if (get_value(DATA_SETTINGS, SETTING_SIT_LOCK) == "1") details += ", Sit Lock";

            if (get_value(DATA_SETTINGS, SETTING_ONLINE_ONLY) == "1")
            {
                duration_text += ", online only";
            }

            if (get_value(DATA_SETTINGS, SETTING_HIDE_TIME) == "1")
            {
                send_message(llGetOwner(), "You're locked down. The time is hidden.");
            }
            else
            {
                send_message(llGetOwner(), "You're locked down for " + format_seconds(seconds) + ".");
            }

            send_report("started by " + person + ": " + duration_text + ", " + details);
            setting = "sit";
        }
    }
    else if (setting == "time")
    {
        if ((minutes < 1) || (minutes > MAX_MINUTES))
        {
            error_text = "Give a time from 1 min to " + format_seconds(60 * MAX_MINUTES) +
                " (like 45, 2h or 1h30).";
        }
        else
        {
            save_value(DATA_SETTINGS, SETTING_MINUTES, (string)minutes);
        }
    }
    else if (llListFindList(["sit", "hide", "random", "online"], [setting]) != -1)
    {
        integer index = 2 + llListFindList(["sit", "hide", "random", "online"], [setting]);
        if (value == "") value = (string)(get_value(DATA_SETTINGS, index) != "1");
        else if (value == "on") value = "1";
        else if (value == "off") value = "0";
        else error_text = "Say " + setting + " on or " + setting + " off.";
        if (error_text == "") save_value(DATA_SETTINGS, index, value);
    }
    else
    {
        return FALSE;
    }

    if (error_text != "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, error_text, id);
        return FALSE;
    }

    if ((setting == "sit") && (llLinksetDataRead(DATA_LOCKDOWN) != ""))
    {
        // Sit Lock: hold the seat they are on now, or the ground
        string seat = "";
        if (get_value(DATA_SETTINGS, SETTING_SIT_LOCK) == "1")
        {
            seat = (string)llList2Key(llGetObjectDetails(llGetOwner(), [OBJECT_ROOT]), 0);
            if ((!(llGetAgentInfo(llGetOwner()) & AGENT_SITTING)) || (seat == (string)llGetOwner()))
            {
                seat = "ground";
            }
        }

        save_value(DATA_LOCKDOWN, LOCKDOWN_SEAT, seat);
        g_next_sit_time = 0;
    }

    update_rlv_lock();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    integer now = llGetUnixTime();
    integer is_running = (llLinksetDataRead(DATA_LOCKDOWN) != "");
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer;
    list buttons = llListReplaceList(EMPTY_BUTTONS, ["Back"], 0, 0);
    list options;
    integer i;
    string time_left = format_seconds((integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END) - now);

    if ((id == llGetOwner()) && (get_value(DATA_SETTINGS, SETTING_HIDE_TIME) == "1"))
    {
        time_left = "hidden";
    }

    // The lockdown ended while Add Time was open
    if ((!is_running) && (g_menu_stage == STAGE_ADD_TIME)) g_menu_stage = STAGE_MAIN;

    if (g_menu_stage == STAGE_MAIN)
    {
        string status = "stopped";
        if (is_running)
        {
            status = time_left + " left of " +
                format_seconds((integer)get_value(
                    DATA_LOCKDOWN, LOCKDOWN_END
                ) - (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_START));
            if (time_left == "hidden") status = "running, time hidden";
        }

        if ((llLinksetDataRead("$rlv_enabled") == "0") || (llLinksetDataRead("$rlv_detected") != "1"))
        {
            status += " · no RLV";
        }

        string restriction_text = (string)llGetListLength(llParseString2List(
            llLinksetDataRead("$rlv_cmds:timer"), [","], []
        )) + " chosen";
        if (restriction_text == "0 chosen") restriction_text = "✕";
        description += "Plugins → Timer\n\n▸ Status → " + status +
            "\n  ↳ Time → " + format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_MINUTES)) +
            "\n  ↳ Restrictions → " + restriction_text;
        options = ["Sit Lock", "Hide Time", "Random", "Online Only"];

        for (i = 0; i < 4; ++i)
        {
            description += "\n  ↳ " + llList2String(options, i) + " → " +
                llList2String(["✕", "✔"], get_value(DATA_SETTINGS, i + 2) == "1");
        }

        buttons = [
            "Back", "--", "Help",
            "My Reports", "--", "Start",
            "Hide Time", "Random", "Online Only",
            "Time", "Restrictions", "Sit Lock"
        ];
        if (is_running) buttons = llListReplaceList(buttons, ["Add Time", "Release"], 4, 5);
        footer = "Choose what to change.";

        if (!can_change_settings(id))
        {
            buttons = llListReplaceList(EMPTY_BUTTONS, ["Back", "--", "Help"], 0, 2);
            footer = "Only an owner can change the Timer.";

            if (is_running && (id == llGetOwner()))
            {
                buttons = llListReplaceList(buttons, ["Add Time"], 4, 4);
                footer = "Only an owner can end it early. You can add time.";
            }
        }

        if ((get_access_level(id) != 2) || (id == llGetOwner()))
        {
            buttons = llListReplaceList(buttons, ["--"], 3, 3);
        }
        else
        {
            description += "\n▸ My Reports → " +
                llList2String(
                    ["✕", "✔"],
                    llSubStringIndex("," + llLinksetDataRead("$timer_to") + ",", "," + (string)id + ",") != -1
                );
        }
    }
    else
    {
        options = TIME_BUTTONS;
        description += "Timer → Time\n\n  ↳ Time → " +
            format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_MINUTES));
        footer = "How long the lockdown lasts. Custom: type any time up to " +
            format_seconds(60 * MAX_MINUTES) + ".";

        if (g_menu_stage == STAGE_ADD_TIME)
        {
            options = ADD_TIME_BUTTONS;
            description = "\n" + DIVIDER + "\n\n▸ Timer → Add Time\n\n  ↳ Left → " + time_left;
            footer = "Choose how much to add. Custom: type it. An owner can take time off with a minus: -30.";
        }

        buttons = llListReplaceList(buttons, ["Custom"], 3, 3);

        for (i = 0; (i < llGetListLength(options)) && (i < 6); ++i)
        {
            buttons = llListReplaceList(
                buttons,
                [format_seconds(60 * llList2Integer(options, i))],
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)TIMER_LINK);
        g_sit_ready_time = llGetUnixTime() + 5;
        llSetTimerEvent(CHECK_INTERVAL);
    }

    attach(key id)
    {
        if (id)
        {
            integer now = llGetUnixTime();
            g_sit_ready_time = now + LOGIN_WAIT;
            g_next_sit_time = 0;

            if (llLinksetDataRead(DATA_LOCKDOWN) != "")
            {
                // Online Only: the time they were away doesn't count
                if (get_value(DATA_SETTINGS, SETTING_ONLINE_ONLY) == "1")
                {
                    save_value(
                        DATA_LOCKDOWN,
                        LOCKDOWN_END,
                        (string)(
                            (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END) +
                                now - (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_LAST_SEEN)
                        )
                    );
                }

                save_value(DATA_LOCKDOWN, LOCKDOWN_LAST_SEEN, (string)now);
                string time_text = "";
                if (get_value(DATA_SETTINGS, SETTING_HIDE_TIME) != "1")
                {
                    time_text = ": " +
                        format_seconds((integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END) - now) + " left";
                }

                if ((integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END) > now)
                {
                    send_message(llGetOwner(), "You're still locked down" + time_text + ".");
                }
            }
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without a lockdown
            llLinksetDataDeleteFound("^\\$timer", "");
            llLinksetDataDeleteFound("^\\$rlv_(set|cmds):timer$", "");
            llLinksetDataDelete("rlv_req:timer");
            llResetScript();
        }
    }

    timer()
    {
        integer now = llGetUnixTime();
        update_rlv_lock();
        if ((llLinksetDataRead(DATA_LOCKDOWN) == "") || (!llGetAttached())) return;
        integer end = (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_END);
        if (now >= end)
        {
            end_lockdown("the time is up");
            return;
        }

        // Remember when they were last seen, once a minute
        if (now - (integer)get_value(DATA_LOCKDOWN, LOCKDOWN_LAST_SEEN) >= 60)
        {
            save_value(DATA_LOCKDOWN, LOCKDOWN_LAST_SEEN, (string)now);
        }

        // Tell the wearer when the time is almost up
        integer minutes_left = (end - now + 59) / 60;
        if ((llListFindList(WARN_MINUTES, [minutes_left]) != -1) &&
            (minutes_left != g_last_warning) &&
            (get_value(DATA_SETTINGS, SETTING_HIDE_TIME) != "1"))
        {
            g_last_warning = minutes_left;
            send_message(llGetOwner(), format_seconds(60 * minutes_left) + " left in your lockdown.");
        }

        // Sit Lock: they stood up, so sit them back down. Not while something else holds them
        string seat = get_value(DATA_LOCKDOWN, LOCKDOWN_SEAT);
        if ((seat != "") &&
            (now >= g_sit_ready_time) &&
            (now >= g_next_sit_time) &&
            (!(llGetAgentInfo(llGetOwner()) & AGENT_SITTING)) &&
            (llLinksetDataRead("$rlv_enabled") != "0") &&
            (llLinksetDataRead("$rlv_detected") == "1") &&
            (llLinksetDataRead("$leash_now") == "") &&
            (llLinksetDataRead("$anim_park") == "") &&
            (llLinksetDataRead("$sit_seat") == "") &&
            (llLinksetDataRead("$captured") == ""))
        {
            g_next_sit_time = now + SIT_RETRY;

            if ((seat != "ground") && (llGetObjectDetails((key)seat, [OBJECT_POS]) == []))
            {
                // The seat is gone
                save_value(DATA_LOCKDOWN, LOCKDOWN_SEAT, "");
                update_rlv_lock();
                send_message(llGetOwner(), "Sit Lock let go: the seat is gone.");
                send_report("Sit Lock let go: the seat isn't in their region");
            }
            else
            {
                string command = "sit:" + seat + "=force";
                if (seat == "ground") command = "sitground=force";
                llMessageLinked(
                    LINK_THIS,
                    RLV_FORCE,
                    command + "|sit,unsit,sittp|" + get_value(DATA_LOCKDOWN, LOCKDOWN_RANK),
                    NULL_KEY
                );
            }
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        integer index;
        list receivers;

        if (!get_access_level(id))
        {
            llMessageLinked(
                LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see the Timer.", id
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

                // The locked wearer came straight from the main menu
                if ((id == llGetOwner()) &&
                    (get_access_level(id) != 2) &&
                    (llLinksetDataRead("$lock_status") == "1"))
                {
                    llMessageLinked(LINK_THIS, MAIN_MENU, "", id);
                }
                else
                {
                    llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
                }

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
        else if ((msg == "My Reports") && (get_access_level(id) == 2) && (id != llGetOwner()))
        {
            receivers = llParseString2List(llLinksetDataRead("$timer_to"), [","], []);
            index = llListFindList(receivers, [(string)id]);
            if (index == -1) receivers += [(string)id];
            else receivers = llDeleteSubList(receivers, index, index);
            llLinksetDataWrite("$timer_to", llDumpList2String(receivers, ","));
        }
        else if (msg == "Add Time")
        {
            g_menu_stage = STAGE_ADD_TIME;
        }
        else if (msg == "Release")
        {
            change_setting(id, "release", "");
        }
        else if ((msg == "Custom") && ((g_menu_stage == STAGE_TIME) || (g_menu_stage == STAGE_ADD_TIME)))
        {
            llListenRemove(g_menu_listener);
            g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
            llTextBox(
                id,
                "\n" + DIVIDER + "\n\n▸ Timer → " +
                    llList2String(["Time", "", "Add Time"], g_menu_stage - 1) +
                    "\n\n  ↳ Like → 45 (minutes), 2h, 1h30, 2d\n  ↳ Up to → " +
                    format_seconds(60 * MAX_MINUTES) + "\n\n" + DIVIDER + "\nType the time.",
                g_menu_channel - 1
            );
            return;
        }
        else if (g_menu_stage == STAGE_ADD_TIME)
        {
            if (msg != "--") change_setting(id, "add", msg);
        }
        else if (!can_change_settings(id))
        {
            if (msg != "--")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Timer.", id);
            }
        }
        else if (g_menu_stage == STAGE_MAIN)
        {
            if (msg == "Time")
            {
                g_menu_stage = STAGE_TIME;
            }
            else if (msg == "Restrictions")
            {
                // They choose the restrictions there, and Back returns here
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, RLV_RESTRICTIONS_MENU, "for:timer", id);
                return;
            }
            else if (msg == "Start")
            {
                change_setting(id, "start", "");
            }
            else
            {
                index = llListFindList(["Sit Lock", "Hide Time", "Random", "Online Only"], [msg]);
                if (index != -1)
                {
                    change_setting(id, llList2String(["sit", "hide", "random", "online"], index), "");
                }
            }
        }
        else if (msg != "--")
        {
            change_setting(id, "time", msg);
        }

        open_dialog(id);
    }

    linkset_data(integer action, string name, string value)
    {
        if (name == "$auth_users")
        {
            // Someone who is no longer an owner loses My Reports
            list receivers = llParseString2List(llLinksetDataRead("$timer_to"), [","], []);
            integer index = llGetListLength(receivers);
            while (index--)
            {
                if (llSubStringIndex("," + value + ",", "," + llList2String(receivers, index) + ",2,") == -1)
                {
                    receivers = llDeleteSubList(receivers, index, index);
                }
            }

            llLinksetDataWrite("$timer_to", llDumpList2String(receivers, ","));
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == TIMER_LINK)
        {
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llToLower(llDumpList2String(llDeleteSubList(words, 0, 0), " "));

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see the Timer.", id
                );
            }
            else if (llListFindList(
                ["start", "release", "add", "time", "sit", "hide", "random", "online"], [command]
            ) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, value))
            {
                send_message(id, "Timer → " + llStringTrim(command + " " + value, STRING_TRIM));
            }
        }
        else if (num == RLV_CHECKED)
        {
            if (g_sit_ready_time > llGetUnixTime() + 3) g_sit_ready_time = llGetUnixTime() + 3;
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
