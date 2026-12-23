// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  curfew.lsl   (in-world name: "*curfew")
//
//  Keeps the wearer at Home during set hours, on the chosen days.
//
//    Home       the spot saved in Settings → Set Home.
//    Radius     how far from it still counts, or Parcel for the whole parcel.
//    Teleport   teleports them Home when the curfew starts.
//    Lockdown   no teleporting away. Leaving Home gives them a few seconds
//               to go back, then they are teleported.
//    Skip Next  skips the next curfew. Release ends the one that's on now.
//
//  A leash, Park or sit by someone with a higher rank keeps them where
//  they are. The times are Second Life time.
//
//  Chat: curfew on | off | start | end | radius | teleport | lockdown | skip | release
//
//  Saved in linkset data:
//    $curfew         on|start|end|days|radius|teleport|lockdown|set by rank|skipped day
//                    start and end are minutes after midnight, radius 0 = Parcel
//    $curfew_to      the owners who get reports
//    rlv_req:curfew  Lockdown's restrictions, while they are on
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME           = "Curfew";                    // the button on the Plugins page
integer CURFEW_LINK           = 8200;                        // this plugin's link number
float   CHECK_INTERVAL        = 5.0;                         // seconds between checks
list    WARN_MINUTES          = [15, 5, 1];                  // minutes before the start that the wearer is told
integer LEAVE_TIME            = 10;                          // Lockdown: seconds away from Home before the teleport
integer MAX_TELEPORT_TRIES    = 3;
integer TELEPORT_RETRY_WAIT   = 60;                          // seconds between tries
integer LOGIN_WAIT            = 40;                          // longest wait for the RLV check after a login
integer MAX_RADIUS            = 1000;                        // metres
string  LOCKDOWN_RESTRICTIONS = "tploc,tplm,tplure";
string  TELEPORT_LIFTS        = "tploc,tplm,tplocal,unsit";  // the collar's own restrictions taken off for the teleport
string  DEFAULT_SETTINGS      = "0|1320|420|127|0|1|1|0|";   // same order as $curfew above
string  REPORT_NAME           = ":";                         // the name reports come from
string  HELP_NOTECARD         = "~Curfew_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_FORCE                 = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer RLV_CHECKED               = 3004;      // the RLV check is done
integer CHAT_COMMAND              = 7000;      // "plugins" opens the Plugins page
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;
integer SAY_IM                    = 9994;      // an IM to id: name + "\n" + text
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again
integer LEASH_SET                 = 23274277;  // "" lets go of the leash

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTING NUMBERS (their place in $curfew)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer SETTING_ENABLED  = 0;
integer SETTING_START    = 1;
integer SETTING_END      = 2;
integer SETTING_DAYS     = 3;  // added together: 1 = Sunday, 2 = Monday, 4 = Tuesday ... 64 = Saturday
integer SETTING_RADIUS   = 4;
integer SETTING_TELEPORT = 5;
integer SETTING_LOCKDOWN = 6;
integer SETTING_SET_BY   = 7;  // "2" = an owner, "0" = the wearer
integer SETTING_SKIPPED  = 8;  // the day number of a curfew that doesn't happen

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

list   DAY_NAMES    = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
list   TIME_BUTTONS = ["− 1 h", "− 15 m", "+ 15 m", "+ 1 h"];
string DIVIDER      = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_MAIN        = 0;
integer STAGE_START       = 1;
integer STAGE_END         = 2;
integer STAGE_DAYS        = 3;
integer STAGE_RADIUS      = 4;
integer STAGE_TYPE_TIME   = 5;
integer STAGE_TYPE_RADIUS = 6;

// How the next curfew that's on was found (g_start_type)
integer START_NORMAL = 0;
integer START_LOGIN  = 1;
integer START_QUIET  = 2;  // the script restarted: say nothing

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // the text boxes answer on the channel below it
integer g_menu_listener;
integer g_menu_stage;
integer g_typed_stage;   // which time is being typed

// The curfew
integer g_current_day = -1;  // day number of the curfew that's on, -1 = none
integer g_next_day;          // day number of the next one (get_minutes_to_start fills it in)
integer g_start_type  = 2;
integer g_ready_time;        // the checks wait until then after a login
integer g_last_warning;      // the minutes last said

// Away from Home
integer g_is_away;
integer g_next_teleport_time;  // 0 = none
integer g_teleport_tries;

// Where Home's region is on the grid
string g_home_region;
vector g_home_corner;  // ZERO_VECTOR = not known yet
key    g_home_query;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

vector get_wearer_position()
{
    return llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
}

// A link that viewers show as the person's name.
string get_name_link(key person)
{
    return "secondlife:///app/agent/" + (string)person + "/about";
}

// A map link to where the wearer is.
string get_location_link()
{
    vector position = get_wearer_position();
    return "http://maps.secondlife.com/secondlife/" + llEscapeURL(llGetRegionName()) + "/" +
        (string)((integer)position.x) + "/" + (string)((integer)position.y) + "/" +
        (string)((integer)position.z);
}

// Minutes after midnight as "07:05".
string format_time(integer minutes)
{
    return llGetSubString((string)(100 + minutes / 60), 1, 2) + ":" +
        llGetSubString((string)(100 + minutes % 60), 1, 2);
}

// 45 min, 3 h 12 min, 2 d 5 h.
string format_duration(integer minutes)
{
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

send_report(string text)
{
    list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
    string receivers = "," + llLinksetDataRead("$curfew_to") + ",";
    string msg = REPORT_NAME + "\n" + get_name_link(llGetOwner()) + " · " +
        format_time((integer)llGetWallclock() / 60) + " SLT Curfew → " + text;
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

// One part of $curfew.
string get_setting(integer index)
{
    string saved = llLinksetDataRead("$curfew");
    if (saved == "") saved = DEFAULT_SETTINGS;

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

save_setting(integer index, string value)
{
    string saved = llLinksetDataRead("$curfew");
    if (saved == "") saved = DEFAULT_SETTINGS;
    llLinksetDataWrite(
        "$curfew",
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
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change this curfew.", id);
        return FALSE;
    }

    string error_text = "";
    integer curfew_day = get_current_curfew();

    if ((setting == "start") || (setting == "end"))
    {
        // Takes 22:00, 22.00, 10pm, 10:30 pm, 7 and 2230
        value = llToLower(llStringTrim(value, STRING_TRIM));
        list parts = llParseString2List(value, [":", ".", " ", "am", "pm"], []);
        integer hours = (integer)llList2String(parts, 0);
        integer minutes = (integer)llList2String(parts, 1);

        if ((hours > 99) && (llGetListLength(parts) == 1))
        {
            minutes = hours % 100;
            hours = hours / 100;
        }

        if ((llSubStringIndex(value, "pm") != -1) && (hours < 12)) hours += 12;
        if ((llSubStringIndex(value, "am") != -1) && (hours == 12)) hours = 0;
        integer setting_index = 1 + (setting == "end");
        if ((value == "") ||
            (llSubStringIndex("0123456789", llGetSubString(value, 0, 0)) == -1) ||
            (hours > 23) ||
            (minutes > 59))
        {
            error_text = "Type a time like 22:00, 10pm or 7:30am.";
        }
        else if ((string)(hours * 60 + minutes) == get_setting(3 - setting_index))
        {
            error_text = "Start and End can't be the same time.";
        }
        else
        {
            save_setting(setting_index, (string)(hours * 60 + minutes));
        }
    }
    else if (setting == "days")
    {
        save_setting(SETTING_DAYS, (string)((integer)value & 127));
    }
    else if (setting == "radius")
    {
        integer radius = (integer)value;
        if (llToLower(value) == "parcel")
        {
            radius = 0;
        }
        else if ((radius < 1) || (radius > MAX_RADIUS))
        {
            error_text = "The radius is 1 to " + (string)MAX_RADIUS + " metres, or Parcel.";
        }

        if (error_text == "") save_setting(SETTING_RADIUS, (string)radius);
    }
    else if ((setting == "teleport") || (setting == "lockdown"))
    {
        integer setting_index = 5 + (setting == "lockdown");
        if (value == "") value = (string)(get_setting(setting_index) != "1");
        else if (value == "on") value = "1";
        else if (value == "off") value = "0";
        else error_text = "Say " + setting + " on or " + setting + " off.";
        if (error_text == "") save_setting(setting_index, value);
    }
    else if (setting == "on")
    {
        if (llLinksetDataRead("$set_home") == "")
        {
            error_text = "No home is set. Set it in Settings → Set Home while " +
                llList2String(["the wearer stands", "you stand"], id == llGetOwner()) +
                " on the home spot.";
        }
        else
        {
            save_setting(SETTING_ENABLED, "1");
            save_setting(SETTING_SKIPPED, "");
            send_message(
                llGetOwner(),
                "Curfew is on: " + format_time((integer)get_setting(SETTING_START)) + " → " +
                    format_time((integer)get_setting(SETTING_END)) + " SLT. Be at home by then."
            );
            send_report(
                "turned on by " + get_name_link(id) + ", " +
                    format_time((integer)get_setting(SETTING_START)) + " → " +
                    format_time((integer)get_setting(SETTING_END)) + " SLT"
            );
        }
    }
    else if (setting == "off")
    {
        save_setting(SETTING_ENABLED, "0");
        update_rlv_lock(FALSE);
        g_current_day = -1;
        send_message(llGetOwner(), "Curfew is off.");
        send_report("turned off by " + get_name_link(id));
    }
    else if (setting == "skip")
    {
        // Pressed again, the next curfew is back on
        if (curfew_day != -1)
        {
            error_text = "A curfew is on now. Use Release to end it.";
        }
        else if (get_minutes_to_start() == -1)
        {
            error_text = "No days are chosen.";
        }
        else if ((string)g_next_day == get_setting(SETTING_SKIPPED))
        {
            save_setting(SETTING_SKIPPED, "");
            send_message(llGetOwner(), "Your next curfew is back on.");
            send_report("the next one is back on (" + get_name_link(id) + ")");
        }
        else
        {
            save_setting(SETTING_SKIPPED, (string)g_next_day);
            send_message(llGetOwner(), "Your next curfew is skipped.");
            send_report("the next one is skipped (" + get_name_link(id) + ")");
        }
    }
    else if (setting == "release")
    {
        if (curfew_day == -1)
        {
            error_text = "No curfew is on now.";
        }
        else
        {
            save_setting(SETTING_SKIPPED, (string)curfew_day);
            update_rlv_lock(FALSE);
            g_current_day = -1;
            send_message(llGetOwner(), "You're released from this curfew.");
            send_report("released by " + get_name_link(id));
        }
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
    save_setting(SETTING_SET_BY, (string)(2 * (id != llGetOwner())));

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CURFEW TIMES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Days since 1970, in Second Life time.
integer get_day_number()
{
    integer slt_offset = (((integer)llGetGMTclock() - (integer)llGetWallclock() + 88200) % 86400) / 3600 * 3600;
    return (llGetUnixTime() - slt_offset) / 86400;
}

// The day number of the curfew that's on now, or -1. One that goes past midnight
// belongs to the day it started.
integer get_current_curfew()
{
    if (get_setting(SETTING_ENABLED) != "1") return -1;
    integer minutes = (integer)llGetWallclock() / 60;
    integer start = (integer)get_setting(SETTING_START);
    integer end = (integer)get_setting(SETTING_END);
    integer day = get_day_number();

    if (start < end)
    {
        if ((minutes < start) || (minutes >= end)) return -1;
    }
    else if (minutes < end)
    {
        // It started yesterday
        --day;
    }
    else if (minutes < start)
    {
        return -1;
    }

    // Is this day chosen? 1970-01-01 was a Thursday (4)
    if (!(((integer)get_setting(SETTING_DAYS) >> ((day + 4) % 7)) & 1)) return -1;

    // This one was skipped or released
    if ((string)day == get_setting(SETTING_SKIPPED)) return -1;

    return day;
}

// Minutes until the next curfew, or -1. Saves its day in g_next_day.
integer get_minutes_to_start()
{
    integer minutes = (integer)llGetWallclock() / 60;
    integer start = (integer)get_setting(SETTING_START);
    integer day = get_day_number();
    integer days_ahead;

    for (days_ahead = 0; days_ahead < 8; ++days_ahead)
    {
        if ((((integer)get_setting(SETTING_DAYS) >> ((day + days_ahead + 4) % 7)) & 1) &&
            ((days_ahead > 0) || (minutes < start)))
        {
            g_next_day = day + days_ahead;
            return days_ahead * 1440 + start - minutes;
        }
    }

    return -1;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// HOME
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// 1 = at Home, 0 = away, -1 = no Home is set.
integer is_at_home()
{
    list home = llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []);
    if (llGetListLength(home) < 4) return -1;
    vector position = get_wearer_position();
    if (get_setting(SETTING_RADIUS) == "0")
    {
        return (llList2String(
            llGetParcelDetails(position, [PARCEL_DETAILS_ID]), 0
        ) == llList2String(home, 0));
    }

    return ((llGetRegionName() == llList2String(home, 2)) &&
        (llVecDist(position, (vector)llList2String(home, 3)) <= (float)get_setting(SETTING_RADIUS)));
}

update_rlv_lock(integer turn_on)
{
    string wanted = "";
    if (turn_on) wanted = LOCKDOWN_RESTRICTIONS;

    if (llLinksetDataRead("rlv_req:curfew") != wanted)
    {
        if (turn_on) llLinksetDataWrite("rlv_req:curfew", wanted);
        else llLinksetDataDelete("rlv_req:curfew");
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

send_wearer_home()
{
    list home = llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []);
    string region = llList2String(home, 2);
    if (region == llGetRegionName())
    {
        g_home_region = region;
        g_home_corner = llGetRegionCorner();
    }

    // Ask where Home's region is. The answer comes in dataserver, which teleports them
    if ((region != g_home_region) || (g_home_corner == ZERO_VECTOR))
    {
        g_home_region = region;
        g_home_corner = ZERO_VECTOR;
        g_home_query = llRequestSimulatorData(region, DATA_SIM_POS);
        return;
    }

    vector position = g_home_corner + (vector)llList2String(home, 3);
    llMessageLinked(
        LINK_THIS,
        RLV_FORCE,
        "tpto:" + (string)position.x + "/" + (string)position.y + "/" + (string)position.z + "=force|" +
            TELEPORT_LIFTS + "|" + get_setting(SETTING_SET_BY),
        NULL_KEY
    );
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    integer minutes = (integer)llGetWallclock() / 60;
    integer start = (integer)get_setting(SETTING_START);
    integer end = (integer)get_setting(SETTING_END);
    integer curfew_day = get_current_curfew();
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer;
    list buttons;
    integer i;

    // A long parcel name is cut, so the dialog stays under 512 bytes
    list home = llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []);
    string home_name = llList2String(home, 1);

    while ((llStringLength(llStringToBase64(home_name)) * 3) / 4 > 16)
    {
        home_name = llDeleteSubString(home_name, -1, -1);
    }

    if (llGetListLength(home) < 4) home_name = "not set";
    string distance = "other region";
    if (llGetRegionName() == llList2String(home, 2))
    {
        distance = (string)((integer)llVecDist(get_wearer_position(), (vector)llList2String(home, 3))) + " m";
    }

    string wearer_line = "\n▸ " + llList2String(["Wearer", "You"], id == llGetOwner()) + " → " +
        llList2String(["away", "at Home"], is_at_home() == 1) + " (" + distance + ")";
    string radius_text = (string)((integer)get_setting(SETTING_RADIUS)) + " m";
    if (get_setting(SETTING_RADIUS) == "0") radius_text = "Parcel";

    if (g_menu_stage == STAGE_MAIN)
    {
        string status = "Off";
        if (curfew_day != -1)
        {
            status = "on, " + format_duration((end - minutes + 1440) % 1440) + " left";
        }
        else if (get_setting(SETTING_ENABLED) == "1")
        {
            integer minutes_left = get_minutes_to_start();
            status = "starts in " + format_duration(minutes_left);
            if (minutes_left == -1) status = "no days chosen";
            else if ((string)g_next_day == get_setting(SETTING_SKIPPED)) status = "next one skipped";
        }

        // Names for the usual sets, or each day from Monday
        integer chosen_days = (integer)get_setting(SETTING_DAYS);
        string days = "";

        for (i = 1; i < 8; ++i)
        {
            if ((chosen_days >> (i % 7)) & 1) days += " " + llList2String(DAY_NAMES, i % 7);
        }

        if (chosen_days == 127) days = " Every day";
        else if (chosen_days == 62) days = " Weekdays";
        else if (chosen_days == 65) days = " Weekends";
        else if (!chosen_days) days = " none";

        if ((llLinksetDataRead("$rlv_enabled") == "0") || (llLinksetDataRead("$rlv_detected") != "1"))
        {
            status += " · no RLV";
        }

        description += "Plugins → Curfew\n\n▸ Status → " + status +
            "\n  ↳ Hours → " + format_time(start) + " → " + format_time(end) + " SLT" +
            "\n  ↳ Days →" + days +
            "\n  ↳ Home → " + home_name + " · " + radius_text +
            "\n  ↳ Teleport → " + llList2String(["✕", "✔"], get_setting(SETTING_TELEPORT) == "1") +
            "\n  ↳ Lockdown → " + llList2String(["✕", "✔"], get_setting(SETTING_LOCKDOWN) == "1") +
            wearer_line;

        string skip_button = "Skip Next";
        if (curfew_day != -1) skip_button = "Release";
        buttons = [
            "Back", "--", "Help",
            "My Reports", skip_button, llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1"),
            "Radius", "Teleport", "Lockdown",
            "Start", "End", "Days"
        ];
        footer = "Choose what to change.";

        if (!can_change_settings(id))
        {
            buttons = [
                "Back", "--", "Help",
                "--", "--", "--",
                "--", "--", "--",
                "--", "--", "--"
            ];
            footer = "Only an owner can change this curfew.";
        }

        if ((get_access_level(id) != 2) || (id == llGetOwner()))
        {
            buttons = llListReplaceList(buttons, ["--"], 3, 3);
        }
        else
        {
            i = (llSubStringIndex("," + llLinksetDataRead("$curfew_to") + ",", "," + (string)id + ",") != -1);
            description += "\n▸ My Reports → " + llList2String(["✕", "✔"], i);
        }
    }
    else if (g_menu_stage < STAGE_DAYS)
    {
        // Start or End
        description += "Curfew → " + llList2String(["Start", "End"], g_menu_stage - 1) +
            "\n\n  ↳ Start → " + format_time(start) + " SLT\n  ↳ End → " + format_time(end) +
            " SLT\n  ↳ Now → " + format_time(minutes) + " SLT";
        footer = "Move it with the buttons, or Type a time.";
        buttons = [
            "Back", "--", "--",
            llList2String(TIME_BUTTONS, 1), "--", llList2String(TIME_BUTTONS, 2),
            llList2String(TIME_BUTTONS, 0), format_time((integer)get_setting(g_menu_stage)), llList2String(TIME_BUTTONS, 3),
            "Type", "--", "--"
        ];
    }
    else if (g_menu_stage == STAGE_DAYS)
    {
        // Days, Monday first
        description += "Curfew → Days\n\n  ↳";

        for (i = 1; i < 8; ++i)
        {
            description += " " + llList2String(DAY_NAMES, i % 7) + " " +
                llList2String(["✕", "✔"], ((integer)get_setting(SETTING_DAYS) >> (i % 7)) & 1);
            if (i == 4) description += "\n  ↳";
        }

        footer = "A curfew past midnight counts for the day it starts.";
        buttons = [
            "Back", "Every Day", "--",
            "Sun", "Weekdays", "Weekends",
            "Thu", "Fri", "Sat",
            "Mon", "Tue", "Wed"
        ];
    }
    else
    {
        // Radius
        description += "Curfew → Radius\n\n  ↳ Radius → " + radius_text + "\n  ↳ Home → " + home_name +
            wearer_line;
        footer = "How far from the home spot still counts as home. Parcel: anywhere on the home parcel, at any height.";
        buttons = [
            "Back", "--", "--",
            "20 m", "50 m", "100 m",
            "2 m", "5 m", "10 m",
            "Parcel", "Custom", "--"
        ];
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)CURFEW_LINK);

        // The script restarted: a curfew that's on carries on quietly
        g_start_type = START_QUIET;
        g_ready_time = llGetUnixTime() + 5;
        llSetTimerEvent(CHECK_INTERVAL);
    }

    attach(key id)
    {
        if (id)
        {
            // Worn: a curfew that's on counts as starting now, after the RLV check
            g_current_day = -1;
            g_start_type = START_LOGIN;
            g_ready_time = llGetUnixTime() + LOGIN_WAIT;
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts without a curfew
            llLinksetDataDeleteFound("^\\$curfew", "");
            llLinksetDataDelete("rlv_req:curfew");
            llResetScript();
        }
    }

    timer()
    {
        integer now = llGetUnixTime();
        integer curfew_day = get_current_curfew();
        update_rlv_lock((curfew_day != -1) && (get_setting(SETTING_LOCKDOWN) == "1"));
        if ((!llGetAttached()) || (now < g_ready_time)) return;

        integer is_home = is_at_home();
        integer has_rlv = ((llLinksetDataRead("$rlv_enabled") != "0") &&
            (llLinksetDataRead("$rlv_detected") == "1"));

        // A curfew ended or started
        if (curfew_day != g_current_day)
        {
            if (g_current_day != -1)
            {
                send_message(llGetOwner(), "Curfew is over.");
                send_report("over");
            }

            g_current_day = curfew_day;
            g_next_teleport_time = 0;
            g_teleport_tries = 0;
            g_is_away = FALSE;

            if ((curfew_day != -1) && (g_start_type != START_QUIET))
            {
                string report_text = "started";
                if (g_start_type == START_LOGIN) report_text = "logged in during curfew";
                string until_text = " until " + format_time((integer)get_setting(SETTING_END)) + " SLT.";
                if (is_home)
                {
                    if (is_home == -1) report_text += " (no Home is set)";
                    else report_text += ", at Home";
                    send_message(llGetOwner(), "Curfew has started. Stay at home" + until_text);
                    send_report(report_text);
                }
                else
                {
                    g_is_away = TRUE;

                    if ((get_setting(SETTING_TELEPORT) == "1") && has_rlv)
                    {
                        g_next_teleport_time = now;
                        send_message(
                            llGetOwner(), "Curfew has started. Teleporting you home. Stay there" + until_text
                        );
                        send_report(report_text + ", away at " + get_location_link() + ", teleporting Home");
                    }
                    else
                    {
                        send_message(llGetOwner(), "Curfew has started. Go home and stay there" + until_text);
                        send_report(report_text + ", away at " + get_location_link());
                    }
                }
            }
        }

        g_start_type = START_NORMAL;

        if (curfew_day == -1)
        {
            // No curfew now: warn before the next one
            integer minutes_left = get_minutes_to_start();
            if ((get_setting(SETTING_ENABLED) == "1") &&
                (minutes_left != -1) &&
                ((string)g_next_day != get_setting(SETTING_SKIPPED)) &&
                (llListFindList(WARN_MINUTES, [minutes_left]) != -1))
            {
                if (minutes_left != g_last_warning)
                {
                    g_last_warning = minutes_left;
                    string warning = "Curfew starts in " + (string)minutes_left + " min (" +
                        format_time((integer)get_setting(SETTING_START)) + " SLT).";
                    if (!is_home) warning += " Head home.";
                    send_message(llGetOwner(), warning);
                }
            }
            else
            {
                g_last_warning = 0;
            }

            return;
        }

        // During the curfew
        if (is_home)
        {
            if (g_is_away)
            {
                g_is_away = FALSE;
                g_next_teleport_time = 0;
                if (g_teleport_tries) send_report("back Home (teleported)");
                else send_report("back Home");
                g_teleport_tries = 0;
            }

            return;
        }

        if (!g_is_away)
        {
            // They just left Home
            g_is_away = TRUE;
            string leave_text = "You left home during curfew. Go back.";
            if (get_setting(SETTING_LOCKDOWN) == "1")
            {
                g_next_teleport_time = now + LEAVE_TIME;
                leave_text = "You left home during curfew. Go back within " + (string)LEAVE_TIME +
                    " seconds, or you'll be teleported home.";
            }

            send_message(llGetOwner(), leave_text);
            send_report("left Home, now at " + get_location_link());
        }

        if (g_next_teleport_time && (now >= g_next_teleport_time))
        {
            g_next_teleport_time = now + TELEPORT_RETRY_WAIT;
            integer rank = (integer)get_setting(SETTING_SET_BY);

            // A leash of the same rank or higher holds them, and so does a Park, sit or capture of a
            // higher rank
            integer is_held = (((llLinksetDataRead("$leash_now") != "") &&
                ((integer)llList2String(
                    llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []), 2
                ) >= rank)) ||
                ((llLinksetDataRead("$anim_park") != "") &&
                    ((integer)llLinksetDataRead("$anim_park") > rank)) ||
                ((llLinksetDataRead("$sit_seat") != "") &&
                    ((integer)llLinksetDataRead("$rank:sit") > rank)) ||
                ((llLinksetDataRead("$captured") != "") && (rank < 1)));

            if (!has_rlv)
            {
                g_next_teleport_time = 0;
                send_report("away, and RLV is off: no teleport Home");
            }
            else if (!is_held)
            {
                if (g_teleport_tries < MAX_TELEPORT_TRIES)
                {
                    ++g_teleport_tries;

                    // A leash of a lower rank lets go, or it would pull them right back
                    string leash_holder = llLinksetDataRead("$leash_holder");
                    if (llLinksetDataRead("$leash_now") != "")
                    {
                        llMessageLinked(LINK_THIS, LEASH_SET, "", NULL_KEY);

                        if (leash_holder != "")
                        {
                            send_message(
                                (key)leash_holder,
                                "Curfew is taking " + get_name_link(llGetOwner()) +
                                    " home, so your leash was released."
                            );
                        }

                        send_report("their leash let go for the teleport");
                    }

                    send_wearer_home();
                }
                else
                {
                    g_next_teleport_time = 0;
                    send_report("couldn't teleport them Home (" + (string)MAX_TELEPORT_TRIES + " tries)");
                }
            }
        }
    }

    dataserver(key query_id, string data)
    {
        // Now it's known where Home is
        if (query_id != g_home_query) return;
        g_home_corner = (vector)data;
        if (g_home_corner != ZERO_VECTOR) send_wearer_home();
    }

    listen(integer channel, string name, key id, string msg)
    {
        // Only a text box's answer while one is open, only buttons otherwise
        if ((channel == g_menu_channel - 1) != (g_menu_stage > STAGE_RADIUS)) return;

        if (!get_access_level(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Curfew.", id);
            return;
        }

        if (g_menu_stage > STAGE_RADIUS)
        {
            if (g_menu_stage == STAGE_TYPE_TIME)
            {
                change_setting(id, llList2String(["start", "end"], g_typed_stage - 1), msg);
                g_menu_stage = g_typed_stage;
            }
            else
            {
                change_setting(id, "radius", msg);
                g_menu_stage = STAGE_RADIUS;
            }

            open_dialog(id);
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
        else if ((msg == "My Reports") && (get_access_level(id) == 2) && (id != llGetOwner()))
        {
            list receivers = llParseString2List(llLinksetDataRead("$curfew_to"), [","], []);
            integer index = llListFindList(receivers, [(string)id]);
            if (index == -1) receivers += [(string)id];
            else receivers = llDeleteSubList(receivers, index, index);
            llLinksetDataWrite("$curfew_to", llDumpList2String(receivers, ","));
        }
        else if (!can_change_settings(id))
        {
            if (msg != "--")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change this curfew.", id);
            }
        }
        else if (g_menu_stage == STAGE_MAIN)
        {
            integer stage_index = llListFindList(["Start", "End", "Days", "Radius"], [msg]);
            if (stage_index != -1) g_menu_stage = stage_index + 1;
            else if (msg == "Teleport") change_setting(id, "teleport", "");
            else if (msg == "Lockdown") change_setting(id, "lockdown", "");
            else if (msg == "Enable") change_setting(id, "on", "");
            else if (msg == "Disable") change_setting(id, "off", "");
            else if (msg == "Skip Next") change_setting(id, "skip", "");
            else if (msg == "Release") change_setting(id, "release", "");
        }
        else if (g_menu_stage < STAGE_DAYS)
        {
            integer minutes = (integer)get_setting(g_menu_stage);
            integer step = llListFindList(TIME_BUTTONS, [msg]);
            if (step != -1)
            {
                change_setting(
                    id,
                    llList2String(["start", "end"], g_menu_stage - 1),
                    format_time((minutes + llList2Integer([-60, -15, 15, 60], step) + 1440) % 1440)
                );
            }
            else if ((msg == "Type") || (msg == format_time(minutes)))
            {
                g_typed_stage = g_menu_stage;
                g_menu_stage = STAGE_TYPE_TIME;
                llListenRemove(g_menu_listener);
                g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                llTextBox(
                    id,
                    "\nType the " + llList2String(["Start", "End"], g_typed_stage - 1) +
                        " time (Second Life time), like 22:00, 10pm or 7:30am:",
                    g_menu_channel - 1
                );
                return;
            }
        }
        else if (g_menu_stage == STAGE_DAYS)
        {
            // One day on or off, or a whole set
            integer days = (integer)get_setting(SETTING_DAYS);
            integer day_index = llListFindList(DAY_NAMES, [msg]);
            if (day_index != -1) days = days ^ (1 << day_index);
            else if (msg == "Every Day") days = 127;
            else if (msg == "Weekdays") days = 62;
            else if (msg == "Weekends") days = 65;

            if (days != (integer)get_setting(SETTING_DAYS))
            {
                change_setting(id, "days", (string)days);
            }
        }
        else if (msg == "Custom")
        {
            g_menu_stage = STAGE_TYPE_RADIUS;
            llListenRemove(g_menu_listener);
            g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
            llTextBox(
                id,
                "\nType the radius in metres (1 to " + (string)MAX_RADIUS + "), or Parcel:",
                g_menu_channel - 1
            );
            return;
        }
        else if (msg == "Parcel")
        {
            change_setting(id, "radius", "parcel");
        }
        else if ((integer)msg)
        {
            change_setting(id, "radius", (string)((integer)msg));
        }

        open_dialog(id);
    }

    linkset_data(integer action, string name, string value)
    {
        if (action == LINKSETDATA_RESET)
        {
            // Everything was reset
            g_current_day = -1;
            g_next_teleport_time = 0;
            g_is_away = FALSE;
        }
        else if (name == "$set_home")
        {
            g_home_region = "";
        }
        else if (name == "$auth_users")
        {
            // Someone who is no longer an owner loses My Reports
            list receivers = llParseString2List(llLinksetDataRead("$curfew_to"), [","], []);
            integer index = llGetListLength(receivers);
            while (index--)
            {
                if (llSubStringIndex("," + value + ",", "," + llList2String(receivers, index) + ",2,") == -1)
                {
                    receivers = llDeleteSubList(receivers, index, index);
                }
            }

            llLinksetDataWrite("$curfew_to", llDumpList2String(receivers, ","));
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == CURFEW_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llToLower(llDumpList2String(llDeleteSubList(words, 0, 0), " "));

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Curfew.", id
                );
            }
            else if (llListFindList(
                ["on", "off", "start", "end", "radius", "teleport", "lockdown", "skip", "release"], [command]
            ) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, value))
            {
                send_message(id, "Curfew → " + llStringTrim(command + " " + value, STRING_TRIM));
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
