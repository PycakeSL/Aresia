// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  antiafk.lsl   (in-world name: "*antiafk")
//
//  Notices when the wearer goes AFK, and can punish it. Movement keys,
//  moving the camera, typing, local chat and this menu count as activity.
//
//    Idle       after this long without activity (or when the viewer goes
//               Away) the wearer is asked "Are you there?". No answer = AFK.
//    Checks     asks at random times, even while they're active. Only the
//               button counts, and it's in a different place each time.
//    Announce   says it in local chat when they go AFK and come back.
//    Send Home  teleports them Home (Settings → Set Home).
//    Penalty    restrictions while they're AFK, and for a while after.
//    Breaks     the wearer may take a break from it.
//
//  Any activity ends an AFK. Relogging ends it too, with the Penalty.
//
//  Chat: antiafk on | off | idle | answer | checks | penalty | announce | home | breaks | break | back
//
//  Saved in linkset data:
//    $antiafk           on|idle|answer|checks|announce|send home|penalty|-|breaks|set by rank
//                       (minutes, answer in seconds)
//    $antiafk_now       AFK since|penalty end|break end|last seen (while something is going on)
//    $antiafk_to        the owners who get reports
//    $rlv_set:antiafk   the chosen restrictions
//    $rlv_cmds:antiafk  their RLV commands (made by rlv_restrict.lsl)
//    rlv_req:antiafk    those commands, while they are on
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME    = "AntiAFK";  // the button on the Plugins page
integer ANTIAFK_LINK   = 8500;       // this plugin's link number
float   CHECK_INTERVAL = 5.0;        // seconds between checks
float   CAMERA_MOVE    = 0.05;       // metres the camera has to move to count as activity
float   CAMERA_TURN    = 0.02;       // radians it has to turn (about 1 degree)

// The menus' choices
list IDLE_BUTTONS    = [5, 10, 15, 20, 30, 60];    // minutes
list ANSWER_BUTTONS  = [30, 60, 120];              // seconds
list CHECKS_BUTTONS  = [15, 30, 60, 120];          // minutes
list PENALTY_BUTTONS = [5, 15, 30, 60, 120, 240];  // minutes, 6 at most
list BREAK_BUTTONS   = [15, 30, 60, 120];          // minutes

integer MAX_MINUTES         = 480;                         // longest Idle, Checks or break
integer MAX_PENALTY_MINUTES = 10080;                       // 7 days
integer LOGIN_WAIT          = 40;                          // longest wait for the RLV check after a login
string  ALARM_SOUND         = "";                          // played with each question (a sound's name or UUID), "" = none
string  TELEPORT_LIFTS      = "tploc,tplm,tplocal,unsit";  // the collar's own restrictions taken off for the teleport
integer SEND_HOME_WAIT      = 60;                          // seconds before the owners hear that Send Home didn't work
string  DEFAULT_SETTINGS    = "0|10|60|0|0|0|15||1|0";     // same order as $antiafk above
string  REPORT_NAME         = ":";                         // the name reports come from
string  HELP_NOTECARD       = "~AntiAFK_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer RLV_RESTRICTIONS_MENU     = 3001;      // "for:antiafk" lets you choose the restrictions there
integer RLV_CHECKED               = 3004;      // the RLV check is done
integer CHAT_COMMAND              = 7000;      // "plugins" opens the Plugins page
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer SAY_IM                    = 9994;      // an IM to id: name + "\n" + text
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$antiafk";
string DATA_STATUS   = "$antiafk_now";

// Their place in $antiafk
integer SETTING_ENABLED   = 0;
integer SETTING_IDLE      = 1;  // 0 = Away Only
integer SETTING_ANSWER    = 2;
integer SETTING_CHECKS    = 3;
integer SETTING_ANNOUNCE  = 4;
integer SETTING_SEND_HOME = 5;
integer SETTING_PENALTY   = 6;
integer SETTING_BREAKS    = 8;
integer SETTING_SET_BY    = 9;  // "2" = an owner, "0" = the wearer

// Their place in $antiafk_now (unix times)
integer STATUS_AFK_SINCE   = 0;
integer STATUS_PENALTY_END = 1;
integer STATUS_BREAK_END   = 2;
integer STATUS_LAST_SEEN   = 3;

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

integer STAGE_MAIN         = 0;
integer STAGE_IDLE         = 1;
integer STAGE_CHECKS       = 2;
integer STAGE_PENALTY      = 3;
integer STAGE_PENALTY_TIME = 4;
integer STAGE_BREAK        = 5;

// Why the wearer is being asked
integer QUESTION_NONE  = 0;
integer QUESTION_IDLE  = 1;
integer QUESTION_CHECK = 2;
integer QUESTION_AWAY  = 3;  // the viewer's own Away

integer NEEDED_PERMISSIONS = 1028;  // PERMISSION_TAKE_CONTROLS and PERMISSION_TRACK_CAMERA added together

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;

// "Are you there?"
integer g_question;  // see the QUESTION_ numbers
integer g_question_time;
integer g_question_channel;
integer g_question_listener;
list    g_question_buttons;
string  g_question_text;

// Activity
integer  g_last_activity;    // unix time
integer  g_was_active;       // since the last check
vector   g_camera_position;  // around the avatar
rotation g_camera_rotation;
integer  g_is_away;          // the viewer's own Away

integer g_next_check_time;  // 0 = not planned yet
integer g_ready_time;       // the checks wait until then after a login
integer g_just_logged_in;
key     g_home_query;
integer g_home_check_time;  // when to look if Send Home worked, 0 = nothing to look at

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
    string receivers = "," + llLinksetDataRead("$antiafk_to") + ",";
    integer minutes = (integer)llGetWallclock() / 60;
    string msg = REPORT_NAME + "\n" + NAME_LINK + (string)llGetOwner() + "/about · " +
        llGetSubString((string)(100 + minutes / 60), 1, 2) + ":" +
        llGetSubString((string)(100 + minutes % 60), 1, 2) + " SLT AntiAFK → " + text;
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

// One part of $antiafk or $antiafk_now.
string get_value(string data_key, integer index)
{
    string saved = llLinksetDataRead(data_key);
    if (saved == "") saved = llList2String([DEFAULT_SETTINGS, "|||"], data_key == DATA_STATUS);

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

save_value(string data_key, integer index, string value)
{
    string saved = llLinksetDataRead(data_key);
    if (saved == "") saved = llList2String([DEFAULT_SETTINGS, "|||"], data_key == DATA_STATUS);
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

// Owners can always change it. The wearer can too, unless an owner set it up.
integer can_change_settings(key id)
{
    return ((get_access_level(id) == 2) ||
        ((id == llGetOwner()) &&
            ((get_value(DATA_SETTINGS, SETTING_SET_BY) != "2") ||
                (get_value(DATA_SETTINGS, SETTING_ENABLED) != "1"))));
}

// Used by the buttons and the chat commands. FALSE when it was refused or not understood.
integer change_setting(key id, string setting, string value)
{
    integer now = llGetUnixTime();

    // Read a time like "90", "2h", "1h30", "2d" or "45s". The amount is in minutes (Answer: seconds)
    integer amount;
    integer number;
    integer i;
    list parts = llParseString2List(llToLower(value), [" "], ["d", "h", "m", "s"]);

    for (i = 0; i < llGetListLength(parts); ++i)
    {
        integer unit = llListFindList(["d", "h", "m", "s"], llList2List(parts, i, i));
        if (unit == -1)
        {
            number = (integer)llList2String(parts, i);
        }
        else
        {
            amount += number * llList2Integer([86400, 3600, 60, 1], unit);
            number = 0;
        }
    }

    if (setting == "answer") amount += number;
    else amount = (amount + 60 * number) / 60;
    string error_text = "";
    if ((setting == "break") || (setting == "back"))
    {
        // The wearer can take a break themselves when Breaks is on
        if ((!can_change_settings(id)) &&
            ((id != llGetOwner()) || (get_value(DATA_SETTINGS, SETTING_BREAKS) != "1")))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can give a break.", id);
            return FALSE;
        }

        if (setting == "back")
        {
            if (get_value(DATA_STATUS, STATUS_BREAK_END) == "")
            {
                error_text = "There's no break on.";
            }
            else
            {
                save_value(DATA_STATUS, STATUS_BREAK_END, "");
                g_last_activity = now;
                send_message(llGetOwner(), "Your AntiAFK break is over.");
                send_report("break ended by " + NAME_LINK + (string)id + "/about");
            }
        }
        else if ((amount < 1) || (amount > MAX_MINUTES))
        {
            error_text = "A break is 1 min to " + format_seconds(60 * MAX_MINUTES) + ".";
        }
        else
        {
            string report_text = "a " + format_seconds(60 * amount) + " break";
            save_value(DATA_STATUS, STATUS_BREAK_END, (string)(now + 60 * amount));
            g_question = QUESTION_NONE;
            llListenRemove(g_question_listener);

            if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
            {
                end_afk(now, ", excused by a break", FALSE);
            }

            if (id == llGetOwner())
            {
                send_message(id, "You're on a " + format_seconds(60 * amount) + " AntiAFK break.");
            }
            else
            {
                send_message(
                    llGetOwner(),
                    NAME_LINK + (string)id + "/about gave you a " + format_seconds(60 * amount) +
                        " AntiAFK break."
                );
            }

            report_text += ", from " + NAME_LINK + (string)id + "/about";
            send_report(report_text);
        }

        if (error_text == "") return TRUE;
        llMessageLinked(LINK_THIS, SAY_ERROR, error_text, id);
        return FALSE;
    }

    if (!can_change_settings(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change AntiAFK.", id);
        return FALSE;
    }

    if (setting == "on")
    {
        save_value(DATA_SETTINGS, SETTING_ENABLED, "1");
        g_last_activity = now;
        g_next_check_time = 0;
        send_message(llGetOwner(), "AntiAFK is on: answer when asked if you're there, or you count as AFK.");
        send_report("turned on by " + NAME_LINK + (string)id + "/about");
    }
    else if (setting == "off")
    {
        // This ends everything: an AFK, the Penalty, a break and a question
        if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
        {
            end_afk(now, ", AntiAFK turned off", FALSE);
        }

        save_value(DATA_SETTINGS, SETTING_ENABLED, "0");
        llLinksetDataDelete(DATA_STATUS);
        g_question = QUESTION_NONE;
        llListenRemove(g_question_listener);
        send_message(llGetOwner(), "AntiAFK is off.");
        send_report("turned off by " + NAME_LINK + (string)id + "/about");
    }
    else if ((setting == "idle") || (setting == "checks") || (setting == "penalty"))
    {
        integer index = llList2Integer([1, 3, 6], llListFindList(["idle", "checks", "penalty"], [setting]));
        integer longest = MAX_MINUTES;
        if (index == SETTING_PENALTY) longest = MAX_PENALTY_MINUTES;

        if ((value == "off") || (value == "away"))
        {
            amount = 0;
        }
        else if ((amount < 1) || (amount > longest))
        {
            error_text = "Give a time from 1 min to " + format_seconds(60 * longest) +
                " (like 45, 2h or 1h30), or off.";
        }

        if (error_text == "") save_value(DATA_SETTINGS, index, (string)amount);
        g_next_check_time = 0;
    }
    else if (setting == "answer")
    {
        if ((amount < 10) || (amount > 300)) error_text = "The answer time is 10 to 300 seconds.";
        else save_value(DATA_SETTINGS, SETTING_ANSWER, (string)amount);
    }
    else if ((setting == "announce") || (setting == "home") || (setting == "breaks"))
    {
        integer index = llList2Integer([4, 5, 8], llListFindList(["announce", "home", "breaks"], [setting]));
        if (value == "") value = (string)(get_value(DATA_SETTINGS, index) != "1");
        else if (value == "on") value = "1";
        else if (value == "off") value = "0";
        else error_text = "Say " + setting + " on or " + setting + " off.";
        if ((error_text == "") &&
            (index == SETTING_SEND_HOME) &&
            (value == "1") &&
            (llLinksetDataRead("$set_home") == ""))
        {
            error_text = "No home is set: Settings → Set Home first.";
        }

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

    // Remember who set it up: an owner or the wearer
    save_value(DATA_SETTINGS, SETTING_SET_BY, (string)(2 * (id != llGetOwner())));
    update_rlv_lock();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// AFK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Puts the Penalty's restrictions on while AFK and during the penalty time.
update_rlv_lock()
{
    string wanted = "";
    if ((get_value(DATA_STATUS, STATUS_AFK_SINCE) != "") ||
        (get_value(DATA_STATUS, STATUS_PENALTY_END) != ""))
    {
        wanted = llLinksetDataRead("$rlv_cmds:antiafk");
    }

    if (llLinksetDataRead("rlv_req:antiafk") != wanted)
    {
        if (wanted == "") llLinksetDataDelete("rlv_req:antiafk");
        else llLinksetDataWrite("rlv_req:antiafk", wanted);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

// extra_text is added to the report. with_penalty is FALSE when the AFK was excused.
end_afk(integer end_time, string extra_text, integer with_penalty)
{
    integer now = llGetUnixTime();
    list status = llParseStringKeepNulls(llLinksetDataRead(DATA_STATUS), ["|"], []);
    while (llGetListLength(status) < 4)
    {
        status += [""];
    }

    integer seconds = end_time - (integer)llList2String(status, 0);
    integer penalty_seconds = 60 * (integer)get_value(DATA_SETTINGS, SETTING_PENALTY);
    string penalty_text = "";

    if (seconds < 0) seconds = 0;
    status = llListReplaceList(llListReplaceList(status, [""], 0, 0), [""], 3, 3);

    if (with_penalty && penalty_seconds && (llLinksetDataRead("$rlv_cmds:antiafk") != ""))
    {
        status = llListReplaceList(status, [(string)(now + penalty_seconds)], 1, 1);
        penalty_text = " Penalty: " + format_seconds(penalty_seconds) + ".";
        extra_text += ", penalty " + format_seconds(penalty_seconds);
    }

    llLinksetDataWrite(DATA_STATUS, llDumpList2String(status, "|"));
    g_question = QUESTION_NONE;
    llListenRemove(g_question_listener);
    g_last_activity = now;
    update_rlv_lock();
    send_message(
        llGetOwner(), "Welcome back. You were AFK for " + format_seconds(seconds) + "." + penalty_text
    );
    send_report("back after " + format_seconds(seconds) + extra_text);

    if (get_value(DATA_SETTINGS, SETTING_ANNOUNCE) == "1")
    {
        send_message(NULL_KEY, NAME_LINK + (string)llGetOwner() + "/about is back.");
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    integer now = llGetUnixTime();
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer;
    list buttons = llListReplaceList(EMPTY_BUTTONS, ["Back"], 0, 0);
    list times;
    integer i;
    string idle_text = "Away Only";

    if ((integer)get_value(DATA_SETTINGS, SETTING_IDLE))
    {
        idle_text = format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_IDLE));
    }

    string checks_text = "✕";
    if ((integer)get_value(DATA_SETTINGS, SETTING_CHECKS))
    {
        checks_text = "every ~" + format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_CHECKS));
    }

    string break_button = "Break";
    if (get_value(DATA_STATUS, STATUS_BREAK_END) != "") break_button = "End Break";
    string they_are = llList2String(["they're", "you're"], id == llGetOwner());
    string penalty_time = "Off";

    if ((integer)get_value(DATA_SETTINGS, SETTING_PENALTY))
    {
        penalty_time = format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_PENALTY));
    }

    if (g_menu_stage == STAGE_MAIN)
    {
        string status = "Off";
        if (get_value(DATA_STATUS, STATUS_BREAK_END) != "")
        {
            status = "on a break, " +
                format_seconds((integer)get_value(DATA_STATUS, STATUS_BREAK_END) - now) + " left";
        }
        else if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
        {
            status = "AFK for " + format_seconds(now - (integer)get_value(DATA_STATUS, STATUS_AFK_SINCE));
        }
        else if (get_value(DATA_STATUS, STATUS_PENALTY_END) != "")
        {
            status = "penalty, " +
                format_seconds((integer)get_value(DATA_STATUS, STATUS_PENALTY_END) - now) + " left";
        }
        else if (get_value(DATA_SETTINGS, SETTING_ENABLED) == "1")
        {
            status = "watching";
            if (g_question != QUESTION_NONE) status = "asking if " + they_are + " there";
        }

        if ((llLinksetDataRead("$rlv_enabled") == "0") || (llLinksetDataRead("$rlv_detected") != "1"))
        {
            status += " · no RLV";
        }

        string restriction_count = (string)llGetListLength(llParseString2List(
            llLinksetDataRead("$rlv_cmds:antiafk"), [","], []
        ));
        string penalty_text = "✕";

        if ((penalty_time != "Off") && (restriction_count != "0"))
        {
            penalty_text = penalty_time + " · " + restriction_count + " chosen";
        }

        description += "Plugins → AntiAFK\n\n▸ Status → " + status +
            "\n  ↳ Idle → " + idle_text +
            "\n  ↳ Checks → " + checks_text +
            "\n  ↳ Penalty → " + penalty_text +
            "\n  ↳ Announce → " +
            llList2String(["✕", "✔"], get_value(DATA_SETTINGS, SETTING_ANNOUNCE) == "1") +
            "\n  ↳ Send Home → " +
            llList2String(["✕", "✔"], get_value(DATA_SETTINGS, SETTING_SEND_HOME) == "1") +
            "\n  ↳ Breaks → " +
            llList2String(["✕", "✔"], get_value(DATA_SETTINGS, SETTING_BREAKS) == "1");
        buttons = [
            "Back", "--", "Help",
            "My Reports", break_button, llList2String(["Enable", "Disable"], get_value(DATA_SETTINGS, SETTING_ENABLED) == "1"),
            "Announce", "Send Home", "Breaks",
            "Idle", "Checks", "Penalty"
        ];
        footer = "Choose what to change.";

        if (!can_change_settings(id))
        {
            buttons = llListReplaceList(EMPTY_BUTTONS, ["Back", "--", "Help"], 0, 2);
            footer = "Only an owner can change AntiAFK.";

            if ((id == llGetOwner()) && (get_value(DATA_SETTINGS, SETTING_BREAKS) == "1"))
            {
                buttons = llListReplaceList(buttons, [break_button], 4, 4);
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
                    llSubStringIndex(
                        "," + llLinksetDataRead("$antiafk_to") + ",", "," + (string)id + ","
                    ) != -1
                );
        }
    }
    else if (g_menu_stage == STAGE_PENALTY)
    {
        // The Penalty page
        description += "AntiAFK → Penalty\n\n  ↳ Time → " + penalty_time + "\n  ↳ Restrictions → " +
            (string)llGetListLength(llParseString2List(llLinksetDataRead("$rlv_cmds:antiafk"), [","], [])) +
            " chosen\n";
        buttons = llListReplaceList(buttons, ["Time", "Restrictions", "Help"], 9, 11);
        footer = "Choose what to change.";
    }
    else
    {
        // The pages with times to choose from
        if (g_menu_stage == STAGE_IDLE)
        {
            times = IDLE_BUTTONS;
            description += "AntiAFK → Idle\n\n  ↳ Idle → " + idle_text + "\n  ↳ Answer → " +
                format_seconds((integer)get_value(DATA_SETTINGS, SETTING_ANSWER));
            footer = "Idle: quiet time before asking. Answer: time to reply. Away Only: only when Away.";

            for (i = 0; i < 3; ++i)
            {
                buttons = llListReplaceList(
                    buttons, ["Answer " + format_seconds(llList2Integer(ANSWER_BUTTONS, i))], 3 + i, 3 + i
                );
            }

            buttons = llListReplaceList(buttons, ["Away Only"], 1, 1);
        }
        else if (g_menu_stage == STAGE_CHECKS)
        {
            times = CHECKS_BUTTONS;
            description += "AntiAFK → Checks\n\n  ↳ Checks → " + checks_text;
            footer = "At random, about this often, " + llList2String(["they", "you"], id == llGetOwner()) +
                " must answer, even while active. The button moves each time.";
            buttons = llListReplaceList(buttons, ["Off"], 7, 7);
        }
        else if (g_menu_stage == STAGE_PENALTY_TIME)
        {
            times = PENALTY_BUTTONS;
            description += "AntiAFK → Penalty Time\n\n  ↳ Time → " + penalty_time;
            footer = "How long the penalty lasts after " + they_are + " back.";
            buttons = llListReplaceList(buttons, ["Off", "Custom"], 3, 4);
        }
        else
        {
            times = BREAK_BUTTONS;
            description += "AntiAFK → Break";
            footer = "AntiAFK rests this long. An AFK on now is excused.";
        }

        for (i = 0; i < llGetListLength(times); ++i)
        {
            buttons = llListReplaceList(
                buttons,
                [format_seconds(60 * llList2Integer(times, i))],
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)ANTIAFK_LINK);

        // Hears only the wearer's local chat
        llListen(0, "", llGetOwner(), "");

        // The script restarted: an AFK that's on carries on
        g_last_activity = llGetUnixTime();
        g_ready_time = g_last_activity + 5;
        if (llGetAttached()) llRequestPermissions(llGetOwner(), NEEDED_PERMISSIONS);
        llSetTimerEvent(CHECK_INTERVAL);
    }

    attach(key id)
    {
        if (id)
        {
            // Worn: start fresh. The first check ends an AFK they logged off with
            g_last_activity = llGetUnixTime();
            g_ready_time = g_last_activity + LOGIN_WAIT;
            g_just_logged_in = TRUE;
            g_question = QUESTION_NONE;
            g_next_check_time = 0;
            g_home_check_time = 0;
            llRequestPermissions(id, NEEDED_PERMISSIONS);
        }
    }

    run_time_permissions(integer perms)
    {
        // The keys keep working as always
        if (perms & PERMISSION_TAKE_CONTROLS)
        {
            llTakeControls(
                CONTROL_FWD | CONTROL_BACK | CONTROL_LEFT | CONTROL_RIGHT | CONTROL_ROT_LEFT | CONTROL_ROT_RIGHT | CONTROL_UP | CONTROL_DOWN,
                TRUE,
                TRUE
            );
        }
    }

    control(key id, integer held, integer key_changes)
    {
        g_was_active = TRUE;
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without AntiAFK
            llLinksetDataDeleteFound("^\\$antiafk", "");
            llLinksetDataDeleteFound("^\\$rlv_(set|cmds):antiafk$", "");
            llLinksetDataDelete("rlv_req:antiafk");
            llResetScript();
        }
    }

    timer()
    {
        integer now = llGetUnixTime();

        // The penalty time is over
        if ((get_value(DATA_STATUS, STATUS_PENALTY_END) != "") &&
            (now >= (integer)get_value(DATA_STATUS, STATUS_PENALTY_END)))
        {
            save_value(DATA_STATUS, STATUS_PENALTY_END, "");
            if (llGetAttached()) send_message(llGetOwner(), "Your AFK penalty is over.");
        }

        update_rlv_lock();
        if ((!llGetAttached()) || (now < g_ready_time)) return;

        if (g_home_check_time && (now >= g_home_check_time))
        {
            // Send Home didn't get them there
            g_home_check_time = 0;
            if (llList2String(
                llGetParcelDetails(
                    llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0), [PARCEL_DETAILS_ID]
                ),
                0
            ) != llList2String(llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []), 0))
            {
                send_report("Send Home didn't work, they're not Home (a device or a higher rank may be holding them)");
            }
        }

        if (g_just_logged_in)
        {
            // They logged off while AFK: it ends now
            g_just_logged_in = FALSE;

            if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
            {
                integer last_seen = (integer)get_value(DATA_STATUS, STATUS_LAST_SEEN);
                if (!last_seen) last_seen = (integer)get_value(DATA_STATUS, STATUS_AFK_SINCE);
                end_afk(last_seen, " (logged off while AFK)", TRUE);
            }
        }

        // Look for activity: a key, local chat, a menu, typing or the camera
        integer permissions = llGetPermissions();
        integer agent_info = llGetAgentInfo(llGetOwner());
        integer is_active = (g_was_active || (agent_info & AGENT_TYPING));

        g_was_active = FALSE;

        // The permissions got lost: ask for them again, once a minute
        if (((permissions & NEEDED_PERMISSIONS) != NEEDED_PERMISSIONS) && ((now % 60) < 5))
        {
            llRequestPermissions(llGetOwner(), NEEDED_PERMISSIONS);
        }

        if (permissions & PERMISSION_TRACK_CAMERA)
        {
            list details = llGetObjectDetails(llGetOwner(), [OBJECT_POS, OBJECT_ROT]);
            rotation avatar_rotation = llList2Rot(details, 1);
            vector camera_position = (llGetCameraPos() - llList2Vector(details, 0)) / avatar_rotation;
            rotation camera_rotation = llGetCameraRot() / avatar_rotation;

            if ((llVecDist(camera_position, g_camera_position) > CAMERA_MOVE) ||
                (llAngleBetween(camera_rotation, g_camera_rotation) > CAMERA_TURN))
            {
                is_active = TRUE;
            }

            g_camera_position = camera_position;
            g_camera_rotation = camera_rotation;
        }

        integer was_away = g_is_away;
        g_is_away = ((agent_info & AGENT_AWAY) != 0);

        // On a break: nothing counts until it ends
        if (get_value(DATA_STATUS, STATUS_BREAK_END) != "")
        {
            g_last_activity = now;
            if (now < (integer)get_value(DATA_STATUS, STATUS_BREAK_END)) return;
            save_value(DATA_STATUS, STATUS_BREAK_END, "");
            g_next_check_time = 0;
            send_message(llGetOwner(), "Your AntiAFK break is over.");
            send_report("break over");
        }

        if (get_value(DATA_SETTINGS, SETTING_ENABLED) != "1")
        {
            g_last_activity = now;
            return;
        }

        if (is_active) g_last_activity = now;

        if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
        {
            // They're AFK: any activity brings them back
            if (is_active)
            {
                end_afk(now, "", TRUE);
            }
            else if (now - (integer)get_value(DATA_STATUS, STATUS_LAST_SEEN) >= 60)
            {
                save_value(DATA_STATUS, STATUS_LAST_SEEN, (string)now);
            }

            return;
        }

        if (g_question != QUESTION_NONE)
        {
            // A question is open. Activity answers it too, except for a spot check
            if (is_active && (g_question != QUESTION_CHECK))
            {
                g_question = QUESTION_NONE;
                llListenRemove(g_question_listener);
            }
            else if (now >= g_question_time + (integer)get_value(DATA_SETTINGS, SETTING_ANSWER))
            {
                // No answer in time: AFK
                integer afk_since = g_last_activity;
                string reason = "no activity for " + format_seconds(now - g_last_activity);

                if (g_question == QUESTION_CHECK)
                {
                    afk_since = g_question_time;
                    reason = "missed a spot check";
                }
                else if (g_question == QUESTION_AWAY)
                {
                    reason = "Away in their viewer, no answer";
                }

                g_question = QUESTION_NONE;
                list status = llParseStringKeepNulls(llLinksetDataRead(DATA_STATUS), ["|"], []);
                while (llGetListLength(status) < 4)
                {
                    status += [""];
                }

                llLinksetDataWrite(
                    DATA_STATUS,
                    llDumpList2String(
                        llListReplaceList(
                            llListReplaceList(status, [(string)afk_since], 0, 0), [(string)now], 3, 3
                        ),
                        "|"
                    )
                );
                update_rlv_lock();
                send_message(llGetOwner(), "No answer, so you count as AFK. Anything you do ends it.");

                if (get_value(DATA_SETTINGS, SETTING_ANNOUNCE) == "1")
                {
                    send_message(NULL_KEY, NAME_LINK + (string)llGetOwner() + "/about is AFK.");
                }

                vector position = llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
                reason = "AFK at http://maps.secondlife.com/secondlife/" + llEscapeURL(llGetRegionName()) +
                    "/" + (string)((integer)position.x) + "/" + (string)((integer)position.y) + "/" +
                    (string)((integer)position.z) + ": " + reason;

                if (get_value(DATA_SETTINGS, SETTING_SEND_HOME) == "1")
                {
                    // Send Home, unless something keeps them where they are
                    list home = llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []);
                    string home_problem = "";

                    if (llGetListLength(home) < 4)
                    {
                        home_problem = "no Home is set";
                    }
                    else if (llList2String(
                        llGetParcelDetails(position, [PARCEL_DETAILS_ID]), 0
                    ) == llList2String(home, 0))
                    {
                        home_problem = "home";
                    }
                    else if ((llLinksetDataRead("$rlv_enabled") == "0") ||
                        (llLinksetDataRead("$rlv_detected") != "1"))
                    {
                        home_problem = "RLV is off";
                    }
                    else if (llLinksetDataRead("$leash_now") != "")
                    {
                        home_problem = "leashed";
                    }
                    else if (llLinksetDataRead("$captured") != "")
                    {
                        home_problem = "captured";
                    }
                    else if ((llLinksetDataRead("$anim_park") != "") ||
                        (llLinksetDataRead("$sit_seat") != ""))
                    {
                        home_problem = "held in place";
                    }

                    if (home_problem == "")
                    {
                        g_home_query = llRequestSimulatorData(llList2String(home, 2), DATA_SIM_POS);
                        g_home_check_time = now + SEND_HOME_WAIT;
                        reason += ", sending them Home";
                    }
                    else if (home_problem == "home")
                    {
                        reason += ", already Home";
                    }
                    else
                    {
                        reason += ", not sent Home (" + home_problem + ")";
                    }
                }

                send_report(reason);
            }

            return;
        }

        // Is it time for a question?
        integer new_question = 0;
        if (g_is_away && !was_away)
        {
            new_question = QUESTION_AWAY;
        }
        else if ((integer)get_value(DATA_SETTINGS, SETTING_IDLE) &&
            (now - g_last_activity >= 60 * (integer)get_value(DATA_SETTINGS, SETTING_IDLE)))
        {
            new_question = QUESTION_IDLE;
        }
        else if ((integer)get_value(DATA_SETTINGS, SETTING_CHECKS))
        {
            if (!g_next_check_time)
            {
                g_next_check_time = now +
                    (integer)(60.0 * (float)get_value(DATA_SETTINGS, SETTING_CHECKS) * (0.5 + llFrand(1.0)));
            }
            else if (now >= g_next_check_time)
            {
                g_next_check_time = 0;
                new_question = QUESTION_CHECK;
            }
        }

        if (new_question)
        {
            // Ask it, with the button in a random place
            string question_reason = "Away, in your viewer";
            if (new_question == QUESTION_IDLE)
            {
                question_reason = "No activity for " +
                    format_seconds(60 * (integer)get_value(DATA_SETTINGS, SETTING_IDLE));
            }

            if (new_question == QUESTION_CHECK) question_reason = "A spot check";
            g_question = new_question;
            g_question_time = now;
            integer button_place = (integer)llFrand(12.0) % 12;
            g_question_buttons = llListReplaceList(EMPTY_BUTTONS, ["I'm Here"], button_place, button_place);
            g_question_text = "\n" + DIVIDER + "\n\n▸ AntiAFK → Are you there?\n\n  ↳ " + question_reason +
                "\n  ↳ Answer within → " +
                format_seconds((integer)get_value(DATA_SETTINGS, SETTING_ANSWER)) + "\n\n" + DIVIDER +
                "\nPress I'm Here, or you'll count as AFK.";
            llListenRemove(g_question_listener);
            g_question_channel = -1 - (integer)llFrand(2000000000.0);
            g_question_listener = llListen(g_question_channel, "", llGetOwner(), "");
            llDialog(llGetOwner(), g_question_text, g_question_buttons, g_question_channel);
            send_message(llGetOwner(), "Are you there? Answer the AntiAFK dialog.");
            if (ALARM_SOUND != "") llPlaySound(ALARM_SOUND, 1.0);
        }
    }

    dataserver(key query_id, string data)
    {
        // Now it's known where Home is: Send Home teleports them
        if ((query_id != g_home_query) || ((vector)data == ZERO_VECTOR)) return;
        vector position = (vector)data +
            (vector)llList2String(llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []), 3);
        llMessageLinked(
            LINK_THIS,
            RLV_FORCE,
            "tpto:" + (string)position.x + "/" + (string)position.y + "/" + (string)position.z +
                "=force|" + TELEPORT_LIFTS + "|" + get_value(DATA_SETTINGS, SETTING_SET_BY),
            NULL_KEY
        );
    }

    listen(integer channel, string name, key id, string msg)
    {
        integer index;
        list receivers;

        // The wearer talked in local chat
        if (!channel)
        {
            g_was_active = TRUE;
            return;
        }

        if (channel == g_question_channel)
        {
            // I'm Here counts even when it's late. Anything else shows the question again
            if (msg == "I'm Here")
            {
                llListenRemove(g_question_listener);

                if (get_value(DATA_STATUS, STATUS_AFK_SINCE) != "")
                {
                    end_afk(llGetUnixTime(), "", TRUE);
                }
                else if (g_question != QUESTION_NONE)
                {
                    g_question = QUESTION_NONE;
                    g_last_activity = llGetUnixTime();
                    send_message(llGetOwner(), "Thank you.");
                }
            }
            else if (g_question != QUESTION_NONE)
            {
                llDialog(llGetOwner(), g_question_text, g_question_buttons, g_question_channel);
            }

            return;
        }

        if (!get_access_level(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see AntiAFK.", id);
            return;
        }

        if (id == llGetOwner()) g_was_active = TRUE;

        if (msg == "Back")
        {
            if (g_menu_stage == STAGE_PENALTY_TIME)
            {
                g_menu_stage = STAGE_PENALTY;
            }
            else if (g_menu_stage != STAGE_MAIN)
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
        else if ((msg == "My Reports") && (get_access_level(id) == 2) && (id != llGetOwner()))
        {
            receivers = llParseString2List(llLinksetDataRead("$antiafk_to"), [","], []);
            index = llListFindList(receivers, [(string)id]);
            if (index == -1) receivers += [(string)id];
            else receivers = llDeleteSubList(receivers, index, index);
            llLinksetDataWrite("$antiafk_to", llDumpList2String(receivers, ","));
        }
        else if (msg == "End Break")
        {
            change_setting(id, "back", "");
        }
        else if (msg == "Break")
        {
            g_menu_stage = STAGE_BREAK;
        }
        else if (g_menu_stage == STAGE_BREAK)
        {
            if (msg != "--") change_setting(id, "break", msg);
            g_menu_stage = STAGE_MAIN;
        }
        else if (!can_change_settings(id))
        {
            if (msg != "--")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change AntiAFK.", id);
            }
        }
        else if (g_menu_stage == STAGE_MAIN)
        {
            index = llListFindList(["Idle", "Checks", "Penalty"], [msg]);
            if (index != -1) g_menu_stage = index + 1;
            else if (msg == "Enable") change_setting(id, "on", "");
            else if (msg == "Disable") change_setting(id, "off", "");
            else if (msg == "Announce") change_setting(id, "announce", "");
            else if (msg == "Send Home") change_setting(id, "home", "");
            else if (msg == "Breaks") change_setting(id, "breaks", "");
        }
        else if (g_menu_stage == STAGE_PENALTY)
        {
            if (msg == "Time")
            {
                g_menu_stage = STAGE_PENALTY_TIME;
            }
            else if (msg == "Restrictions")
            {
                // They choose the restrictions there, and Back returns here
                save_value(DATA_SETTINGS, SETTING_SET_BY, (string)(2 * (id != llGetOwner())));
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, RLV_RESTRICTIONS_MENU, "for:antiafk", id);
                return;
            }
        }
        else
        {
            // A time button, Off, Away Only or Custom
            string setting = llList2String(["idle", "checks", "", "penalty"], g_menu_stage - 1);
            if (llSubStringIndex(msg, "Answer") == 0) setting = "answer";
            if ((msg == "Off") || (msg == "Away Only")) msg = "off";

            if (msg == "Custom")
            {
                llListenRemove(g_menu_listener);
                g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                llTextBox(
                    id,
                    "\n" + DIVIDER +
                        "\n\n▸ AntiAFK → Penalty Time\n\n  ↳ Like → 45 (minutes), 2h, 1h30, 2d\n  ↳ Up to → " +
                        format_seconds(60 * MAX_PENALTY_MINUTES) + "\n\n" + DIVIDER +
                        "\nType how long the penalty lasts.",
                    g_menu_channel - 1
                );
                return;
            }

            if (msg != "--") change_setting(id, setting, msg);
        }

        open_dialog(id);
    }

    linkset_data(integer action, string name, string value)
    {
        if (action == LINKSETDATA_RESET)
        {
            // Everything was reset
            g_question = QUESTION_NONE;
            g_next_check_time = 0;
            llListenRemove(g_question_listener);
        }
        else if (name == "$auth_users")
        {
            // Someone who is no longer an owner loses My Reports
            list receivers = llParseString2List(llLinksetDataRead("$antiafk_to"), [","], []);
            integer index = llGetListLength(receivers);
            while (index--)
            {
                if (llSubStringIndex("," + value + ",", "," + llList2String(receivers, index) + ",2,") == -1)
                {
                    receivers = llDeleteSubList(receivers, index, index);
                }
            }

            llLinksetDataWrite("$antiafk_to", llDumpList2String(receivers, ","));
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == ANTIAFK_LINK)
        {
            // "" from the Plugins page, "rlv" from Restrictions, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llToLower(llDumpList2String(llDeleteSubList(words, 0, 0), " "));

            if (id == llGetOwner()) g_was_active = TRUE;

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see AntiAFK.", id
                );
            }
            else if (llListFindList(
                [
                    "on", "off", "idle", "answer", "checks", "penalty", "announce", "home", "breaks", "break",
                    "back"
                ],
                [command]
            ) == -1)
            {
                g_menu_stage = 3 * (command == "rlv");
                open_dialog(id);
            }
            else if (change_setting(id, command, value))
            {
                send_message(id, "AntiAFK → " + llStringTrim(command + " " + value, STRING_TRIM));
            }
        }
        else if (num == RLV_CHECKED)
        {
            if (g_ready_time > llGetUnixTime() + 3) g_ready_time = llGetUnixTime() + 3;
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
