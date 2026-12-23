// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  spy.lsl   (in-world name: "*spy")
//
//  Tells the owners by IM what the wearer does. Nothing is watched until
//  the wearer agrees to it, and they can take that back while the collar
//  is unlocked. Each kind of report can be turned on and off:
//
//    Home       arrives at Home or leaves it.
//    Detach     takes the HUD or the collar off, or puts it back on.
//    Local      what the wearer says in local chat.
//    Login      logs in: where, how long they were away, RLV and collar.
//    Teleports  teleports, or walks into another region.
//    Activity   lock, weld, leash, access list and RLV changes.
//    Relay      a relay device catches them or lets go.
//    Sitting    sits down on something, or stands up.
//
//  Second Life runs no script at logout, so a logout is only noticed at the
//  next login.
//
//  Chat: spy <kind of report> on | off
//
//  Saved in linkset data:
//    $spy_consent  "1" = the wearer agreed
//    $spy_on       eight times "0" or "1", in the order of WATCH_NAMES
//    $spy_to       the owners who get reports
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME     = "Spy";  // the button on the Plugins page
integer SPY_LINK        = 8100;   // this plugin's link number
float   CHECK_INTERVAL  = 5.0;    // seconds between checks
float   FAST_INTERVAL   = 0.5;    // while Sitting is watched, or a report waits to be sent
integer CONSENT_TIMEOUT = 120;    // seconds the wearer has to answer
string  REPORT_NAME     = ":";    // the name reports come from
integer MAX_CHAT_LENGTH = 200;    // longer chat lines are sent in pieces
integer LOGIN_WAIT      = 40;     // longest wait for the RLV check before the Login report
integer TELEPORT_WAIT   = 3;      // seconds after a teleport before the new place is read
string  HELP_NOTECARD   = "~Spy_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_CHECKED   = 3004;  // the RLV check is done
integer COLLAR_SYNC   = 6000;  // a collar said hello, id = its key
integer CHAT_COMMAND  = 7000;  // "plugins" opens the Plugins page
integer MEMORY_REPORT = 9990;  // bytes to keep free, or "" to say the memory use
integer SAY_DENIED    = 9991;  // settings.lsl says these to id
integer SAY_ERROR     = 9993;
integer SAY_CHAT      = 9995;
integer SAY_IM        = 9994;  // an IM to id: name + "\n" + text

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WHAT IS WATCHED (their place in $spy_on)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

list WATCH_NAMES = ["Home", "Detach", "Local", "Login", "Teleports", "Activity", "Relay", "Sitting"];

integer WATCH_HOME      = 0;
integer WATCH_DETACH    = 1;
integer WATCH_LOCAL     = 2;
integer WATCH_LOGIN     = 3;
integer WATCH_TELEPORTS = 4;
integer WATCH_ACTIVITY  = 5;
integer WATCH_RELAY     = 6;
integer WATCH_SITTING   = 7;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

list PAGE_1_BUTTONS = [
    "Back", "--", "▶",
    "Login", "Detach", "Local",
    "Home", "Teleports", "Sitting",
    "My Reports", "--", "Help"
];
list PAGE_2_BUTTONS = [
    "Back", "◀", "--",
    "--", "--", "--",
    "Activity", "Relay", "--",
    "My Reports", "--", "Help"
];

// Why the wearer arrived (g_arrival_type)
integer ARRIVAL_LOGIN  = 1;
integer ARRIVAL_HUD_ON = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;    // the consent question uses the channel below it
integer g_menu_listener;
integer g_menu_page;       // 0 or 1
integer g_is_withdrawing;  // the Withdraw question is open

// The consent question
integer g_consent_listener;
integer g_consent_expires;  // unix time, 0 = not asking
key     g_consent_asker;

// Reports waiting to be sent, one per line
string  g_waiting_reports;
integer g_chat_listener;
integer g_is_fast;  // the timer runs at FAST_INTERVAL
integer g_next_check_time;

// Being away and coming back (these survive a logout)
integer g_last_worn_time;
integer g_detach_time;          // 0 = the HUD wasn't taken off
integer g_arrival_type;
integer g_seconds_away;
integer g_arrival_report_time;  // 0 = none
integer g_quiet_until;          // just arrived: no other reports before this
integer g_teleport_check_time;  // 0 = none
integer g_region_changes;       // CHANGED_TELEPORT and CHANGED_REGION since then
integer g_is_home     = -1;     // 1 = at Home, 0 = away, -1 = not known yet
integer g_collar_worn = -1;     // 1 = worn, 0 = not worn, -1 = not known yet
key     g_seat;                 // what they sit on, NULL_KEY = nothing
string  g_seat_name;

// How things were, to notice what changed
integer g_was_locked;
integer g_was_welded;
string  g_old_leash_target;
integer g_was_following;
string  g_old_users;
integer g_was_rlv_on;
string  g_old_relay_devices;
list    g_relay_names;  // [device key, name, ...]
integer g_report_lock;  // report the lock at the next check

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

// An object's name and owner.
string get_object_text(key object)
{
    return "'" + llKey2Name(object) + "' (owner: " + get_name_link(llGetOwnerKey(object)) + ")";
}

// Second Life time, like "09:05".
string get_time_text()
{
    integer seconds = (integer)llGetWallclock();
    return llGetSubString((string)(100 + seconds / 3600), 1, 2) + ":" +
        llGetSubString((string)(100 + (seconds % 3600) / 60), 1, 2);
}

// A map link to where the wearer is.
string get_location_link()
{
    vector position = get_wearer_position();
    return "http://maps.secondlife.com/secondlife/" + llEscapeURL(llGetRegionName()) + "/" +
        (string)((integer)position.x) + "/" + (string)((integer)position.y) + "/" +
        (string)((integer)position.z);
}

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// 2 = owner (or the wearer while there is no owner), 1 = the wearer, 0 = anyone else.
integer get_access_level(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if ((llSubStringIndex(users, "," + (string)id + ",2,") != -1) ||
        ((id == llGetOwner()) && (llSubStringIndex(users, ",2,") == -1)))
    {
        return 2;
    }

    return (id == llGetOwner());
}

// TRUE when the wearer agreed and this kind of report is on.
integer is_watching(integer watch_index)
{
    return ((llLinksetDataRead("$spy_consent") == "1") &&
        (llGetSubString(llLinksetDataRead("$spy_on"), watch_index, watch_index) == "1"));
}

list get_report_receivers()
{
    list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
    string wants_reports = "," + llLinksetDataRead("$spy_to") + ",";
    list receivers;
    integer i;

    for (i = 1; i < llGetListLength(users); i += 2)
    {
        string person = llList2String(users, i - 1);
        if ((llList2String(users, i) == "2") &&
            (person != (string)llGetOwner()) &&
            (llSubStringIndex(wants_reports, "," + person + ",") != -1))
        {
            receivers += [person];
        }
    }

    return receivers;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// REPORTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Saves a report to send. The next check sends it, within half a second.
add_report(string label, string text)
{
    g_waiting_reports += "\n" + get_name_link(llGetOwner()) + " · " + get_time_text() + " SLT " + label +
        " → " + text;

    if (!g_is_fast)
    {
        g_is_fast = TRUE;
        llSetTimerEvent(FAST_INTERVAL);
    }
}

// use_settings is FALSE when the HUD is being taken off: there's no time to go through settings.lsl.
send_reports(integer use_settings)
{
    if (g_waiting_reports == "") return;
    list reports = llParseString2List(g_waiting_reports, ["\n"], []);
    list receivers = get_report_receivers();
    integer report_index;

    for (report_index = 0; report_index < llGetListLength(reports); ++report_index)
    {
        integer i = llGetListLength(receivers);
        while (i--)
        {
            if (use_settings)
            {
                llMessageLinked(
                    LINK_THIS,
                    SAY_IM,
                    REPORT_NAME + "\n" + llList2String(reports, report_index),
                    (key)llList2String(receivers, i)
                );
            }
            else
            {
                llInstantMessage((key)llList2String(receivers, i), llList2String(reports, report_index));
            }
        }
    }

    g_waiting_reports = "";
}

// Remembers how things are now, to notice changes later.
remember_status()
{
    g_was_locked = (llLinksetDataRead("$lock_status") == "1");
    g_was_welded = (llLinksetDataRead("$welded") == "1");
    list parts = llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []);
    g_old_leash_target = llList2String(parts, 0);
    g_was_following = (llList2String(parts, 4) == "1");
    g_old_users = llLinksetDataRead("$auth_users");
    g_was_rlv_on = (llLinksetDataRead("$rlv_enabled") != "0");
    g_old_relay_devices = llLinksetDataRead("$relay_sources");
    g_relay_names = [];
    parts = llParseString2List(g_old_relay_devices, [","], []);
    integer i;
    for (i = 0; i < llGetListLength(parts); ++i)
    {
        g_relay_names += [llList2String(parts, i), llKey2Name((key)llList2String(parts, i))];
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Asks the wearer for consent first, then opens the menu.
open_spy(key id)
{
    g_menu_page = 0;

    if (!get_access_level(id))
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only owners and the wearer can use Spy.", id);
    }
    else if (llLinksetDataRead("$spy_consent") == "1")
    {
        open_dialog(id);
    }
    else if (g_consent_expires && (id == llGetOwner()))
    {
        llMessageLinked(
            LINK_THIS,
            SAY_ERROR,
            "You're already being asked something. Answer it, or try again in a moment.",
            id
        );
    }
    else if (g_consent_expires)
    {
        llMessageLinked(
            LINK_THIS, SAY_ERROR, "The wearer is answering something else. Try again in a moment.", id
        );
    }
    else
    {
        g_consent_asker = id;
        g_consent_expires = llGetUnixTime() + CONSENT_TIMEOUT;
        llListenRemove(g_consent_listener);
        g_consent_listener = llListen(g_menu_channel - 1, "", llGetOwner(), "");
        string question = "Turn on Spy?";
        if (id != llGetOwner())
        {
            question = get_name_link(id) + " wants to turn on Spy.";
            send_message(id, "Asking the wearer…");
        }

        llDialog(
            llGetOwner(),
            "\n" + question +
                "\n\nSpy can tell your owners when you arrive at or leave home, take off the HUD or collar, " +
                "what you say in local chat, when you log in (and if RLV is on), where you teleport, what you sit on, " +
                "relay devices that catch you, and collar activity (lock, leash, access).\n\n" +
                "You can take it back while the collar is unlocked. Allow it?",
            ["Yes", "No"],
            g_menu_channel - 1
        );
    }
}

open_dialog(key id)
{
    g_is_withdrawing = FALSE;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    string watched = llLinksetDataRead("$spy_on");
    list shown = [0, 4, 7, 3, 1, 2];
    list buttons = PAGE_1_BUTTONS;

    if (g_menu_page)
    {
        shown = [5, 6];
        buttons = PAGE_2_BUTTONS;
    }

    string description = "\n" + DIVIDER + "\n\n▸ Plugins → Spy\n\n▸ Watching";
    integer i;
    for (i = 0; i < llGetListLength(shown); ++i)
    {
        integer watch_index = llList2Integer(shown, i);
        integer is_on = (llGetSubString(watched, watch_index, watch_index) == "1");
        description += "\n  ↳ " + llList2String(WATCH_NAMES, watch_index) + " → " +
            llGetSubString("✕✔", is_on, is_on);
    }

    description += "\n";

    if (!g_menu_page)
    {
        // A long parcel name is cut, so the dialog stays under 512 bytes
        string home_name = llList2String(
            llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []), 1
        );
        while ((llStringLength(llStringToBase64(home_name)) * 3) / 4 > 36)
        {
            home_name = llDeleteSubString(home_name, -1, -1);
        }

        if (home_name == "") home_name = "not set";
        description += "\n▸ Home → " + home_name;
    }

    integer receiver_count = llGetListLength(get_report_receivers());
    string receiver_text = (string)receiver_count + " Owners";
    if (!receiver_count) receiver_text = "nobody yet";
    else if (receiver_count == 1) receiver_text = "1 Owner";
    description += "\n▸ Reports to → " + receiver_text;

    string footer = "Only an owner can change what Spy watches.";
    if (get_access_level(id) == 2) footer = "Choose what to watch.";
    else buttons = llListReplaceList(buttons, ["--", "--", "--", "--", "--", "--"], 3, 8);

    // The wearer gets Withdraw instead of My Reports
    if (id == llGetOwner())
    {
        buttons = llListReplaceList(buttons, ["Withdraw"], 9, 9);
    }
    else
    {
        integer wants_reports = (llSubStringIndex(
            "," + llLinksetDataRead("$spy_to") + ",", "," + (string)id + ","
        ) != -1);
        description += "\n▸ My Reports → " + llGetSubString("✕✔", wants_reports, wants_reports);
    }

    llDialog(id, description + "\n\n" + DIVIDER + "\n" + footer, buttons, g_menu_channel);
}

// new_value: 1 = on, 0 = off, -1 = the other way. FALSE when it was refused.
integer change_watch(key id, string watch_name, integer new_value)
{
    if (get_access_level(id) != 2)
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change what Spy watches.", id);
        return FALSE;
    }

    integer watch_index = llListFindList(WATCH_NAMES, [watch_name]);
    string watched = llGetSubString(llLinksetDataRead("$spy_on") + "00000000", 0, 7);
    if (new_value == -1) new_value = (llGetSubString(watched, watch_index, watch_index) != "1");

    if (new_value && !watch_index && (llLinksetDataRead("$set_home") == ""))
    {
        llMessageLinked(
            LINK_THIS,
            SAY_ERROR,
            "No home is set. Set it in Settings → Set Home while " +
                llList2String(["the wearer stands", "you stand"], id == llGetOwner()) +
                " on the home parcel.",
            id
        );
        return FALSE;
    }

    llLinksetDataWrite(
        "$spy_on",
        llInsertString(llDeleteSubString(watched, watch_index, watch_index), watch_index, (string)new_value)
    );

    return TRUE;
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)SPY_LINK);
        g_seat = NULL_KEY;
        remember_status();

        // A reset while worn doesn't count as a login
        g_last_worn_time = 0;
        if (llGetAttached()) g_last_worn_time = llGetUnixTime();
        g_quiet_until = llGetUnixTime() + 10;
        llSetTimerEvent(CHECK_INTERVAL);

        // The script restarted because of an update
        if ((llLinksetDataRead("$ho_restart") == "1") && (llLinksetDataRead("$spy_consent") == "1"))
        {
            add_report("HUD", "updated to a new HUD (settings carried over)");
        }
    }

    attach(key id)
    {
        integer now = llGetUnixTime();
        if (id)
        {
            // Put on again: after a login, or after it was taken off
            g_arrival_type = 0;

            if (g_detach_time)
            {
                g_arrival_type = ARRIVAL_HUD_ON;
                g_seconds_away = now - g_detach_time;
            }
            else if (g_last_worn_time)
            {
                g_arrival_type = ARRIVAL_LOGIN;
                g_seconds_away = now - g_last_worn_time;
            }

            g_detach_time = 0;
            g_last_worn_time = now;
            g_arrival_report_time = 0;
            if (g_arrival_type) g_arrival_report_time = now + LOGIN_WAIT;
            g_quiet_until = now + LOGIN_WAIT;
            g_collar_worn = -1;
            g_is_home = -1;
            g_seat = NULL_KEY;
            g_teleport_check_time = 0;
            g_region_changes = 0;
            g_is_fast = FALSE;
            g_next_check_time = 0;
            llSetTimerEvent(CHECK_INTERVAL);
        }
        else if (!llGetAttached())
        {
            // Taken off: send everything now, there's little time
            g_detach_time = now;

            if (llLinksetDataRead("$ho_leaving") != "1")
            {
                if (is_watching(WATCH_DETACH))
                {
                    add_report("HUD", "taken off (nothing is watched until it's back on)");
                }

                send_reports(FALSE);
            }
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // The consent belongs to the old wearer
            llLinksetDataDeleteFound("^\\$spy_", "");
            llResetScript();
        }

        if (change & (CHANGED_TELEPORT | CHANGED_REGION))
        {
            g_region_changes = g_region_changes | (change & (CHANGED_TELEPORT | CHANGED_REGION));
            g_teleport_check_time = llGetUnixTime() + TELEPORT_WAIT;
        }
    }

    timer()
    {
        integer now = llGetUnixTime();
        integer is_worn = (llGetAttached() != 0);
        if (is_worn) g_last_worn_time = now;

        // Sitting: what the wearer sits on now
        if (is_worn)
        {
            key seat = NULL_KEY;
            if (llGetAgentInfo(llGetOwner()) & AGENT_ON_OBJECT)
            {
                seat = llList2Key(llGetObjectDetails(llGetOwner(), [OBJECT_ROOT]), 0);
            }

            if (seat == llGetOwner()) seat = NULL_KEY;

            if (seat != g_seat)
            {
                if (is_watching(WATCH_SITTING) && (now >= g_quiet_until))
                {
                    if (seat != NULL_KEY)
                    {
                        add_report("Sit", get_object_text(seat) + " at " + get_location_link());
                    }
                    else
                    {
                        add_report("Stand", "'" + g_seat_name + "'");
                    }
                }

                g_seat = seat;
                g_seat_name = llKey2Name(seat);
            }
        }

        // Send what's waiting
        send_reports(TRUE);

        // Run faster while Sitting is watched
        integer should_be_fast = is_watching(WATCH_SITTING);
        if (should_be_fast != g_is_fast)
        {
            g_is_fast = should_be_fast;
            if (should_be_fast) llSetTimerEvent(FAST_INTERVAL);
            else llSetTimerEvent(CHECK_INTERVAL);
        }

        // Everything below only runs once per CHECK_INTERVAL
        if (now < g_next_check_time) return;
        g_next_check_time = now + (integer)CHECK_INTERVAL - 1;

        // The wearer didn't answer the consent question
        if (g_consent_expires && (now >= g_consent_expires))
        {
            llListenRemove(g_consent_listener);
            g_consent_expires = 0;

            if (g_consent_asker != llGetOwner())
            {
                send_message(g_consent_asker, "The wearer didn't answer the Spy question.");
            }
        }

        // Listen to local chat only while Local is on
        integer should_listen = (is_watching(WATCH_LOCAL) && is_worn);
        if (should_listen != (g_chat_listener != 0))
        {
            llListenRemove(g_chat_listener);
            g_chat_listener = 0;
            if (should_listen) g_chat_listener = llListen(0, "", llGetOwner(), "");
        }

        // The lock changed. Its rank is saved a moment later, so that's why it waits
        if (g_report_lock)
        {
            g_report_lock = FALSE;
            string lock_rank = llLinksetDataRead("$rank:lock");
            string lock_text = "unlocked";

            if (g_was_locked)
            {
                lock_text = "locked by the wearer";
                if (lock_rank == "2") lock_text = "locked by an owner";
                else if (lock_rank == "1") lock_text = "locked by a trust user";
                else if (lock_rank == "-1") lock_text = "locked by someone with Public or Friends access";
            }

            add_report("Lock", lock_text);
        }

        // They logged in, or put the HUD back on
        if (is_worn && (g_collar_worn == -1) && (now >= g_quiet_until)) g_collar_worn = 0;

        if (g_arrival_report_time && (now >= g_arrival_report_time))
        {
            g_arrival_report_time = 0;
            if (((g_arrival_type == ARRIVAL_LOGIN) && is_watching(WATCH_LOGIN)) ||
                ((g_arrival_type == ARRIVAL_HUD_ON) &&
                    (is_watching(WATCH_DETACH) || is_watching(WATCH_LOGIN))))
            {
                string label = "Login";
                string msg = "after ";
                string msg_end = " offline";

                if (g_arrival_type == ARRIVAL_HUD_ON)
                {
                    label = "HUD";
                    msg = "put back on (off for ";
                    msg_end = ")";
                }

                integer seconds_away = g_seconds_away;
                if (seconds_away < 3600)
                {
                    msg += (string)(seconds_away / 60) + " min";
                }
                else if (seconds_away < 86400)
                {
                    msg += (string)(seconds_away / 3600) + " h " + (string)((seconds_away % 3600) / 60) +
                        " min";
                }
                else
                {
                    msg += (string)(seconds_away / 86400) + " d " +
                        (string)((seconds_away % 86400) / 3600) + " h";
                }

                msg += msg_end;
                string rlv_detected = llLinksetDataRead("$rlv_detected");
                string rlv_text = "NOT found";

                if (llLinksetDataRead("$rlv_enabled") == "0")
                {
                    rlv_text = "off in the collar";
                }
                else if (rlv_detected == "1")
                {
                    rlv_text = "on (" + llGetSubString(llLinksetDataRead("$rlv_version"), 0, 59) + ")";
                }
                else if (rlv_detected == "")
                {
                    rlv_text = "no answer yet";
                }

                msg += " at " + get_location_link();
                if (g_is_home == 1) msg += " · at Home";
                msg += " · RLV: " + rlv_text + " · Collar: " +
                    llList2String(["not worn", "worn", "no answer yet"], g_collar_worn);
                if (g_was_locked) msg += " · Locked";
                add_report(label, msg);
            }
        }

        if (is_worn)
        {
            // Teleports and Home
            if ((!g_teleport_check_time) || (now >= g_teleport_check_time))
            {
                string move_label = "";
                if (g_teleport_check_time && is_watching(WATCH_TELEPORTS))
                {
                    move_label = "Region";
                    if (g_region_changes & CHANGED_TELEPORT) move_label = "Teleport";
                }

                g_teleport_check_time = 0;
                g_region_changes = 0;
                integer is_home = -1;
                string home_data = llLinksetDataRead("$set_home");
                if (home_data != "")
                {
                    is_home = (llList2String(
                        llGetParcelDetails(get_wearer_position(), [PARCEL_DETAILS_ID]), 0
                    ) == llList2String(llParseStringKeepNulls(home_data, ["|"], []), 0));
                }

                string home_text = "";
                if ((g_is_home != -1) && (is_home != -1) && (is_home != g_is_home) && is_watching(WATCH_HOME))
                {
                    home_text = "arrived";

                    if (!is_home)
                    {
                        home_text = "left";
                        if (move_label == "") home_text = "left, now at " + get_location_link();
                    }
                }

                g_is_home = is_home;

                if (now >= g_quiet_until)
                {
                    if (move_label != "") add_report(move_label, get_location_link());
                    if (home_text != "") add_report("Home", home_text);
                }
            }
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        // The wearer talked in local chat
        if (!channel)
        {
            while (msg != "")
            {
                add_report("Chat", llGetSubString(msg, 0, MAX_CHAT_LENGTH - 1));
                msg = llDeleteSubString(msg, 0, MAX_CHAT_LENGTH - 1);
            }

            return;
        }

        // The answer to the consent question
        if (channel != g_menu_channel)
        {
            if (!g_consent_expires) return;
            llListenRemove(g_consent_listener);
            g_consent_expires = 0;

            if (msg != "Yes")
            {
                if (g_consent_asker != llGetOwner())
                {
                    send_message(g_consent_asker, "The wearer declined Spy.");
                }

                return;
            }

            llLinksetDataWrite("$spy_consent", "1");
            if (llLinksetDataRead("$spy_on") == "") llLinksetDataWrite("$spy_on", "00000000");
            send_message(llGetOwner(), "You agreed to Spy. Your owners choose what it watches.");

            if (g_consent_asker != llGetOwner())
            {
                send_message(
                    g_consent_asker, "The wearer agreed to Spy. Turn on My Reports to get its reports."
                );
            }

            add_report("Consent", "agreed");
            open_dialog(g_consent_asker);
            return;
        }

        if (!get_access_level(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only owners and the wearer can use Spy.", id);
            return;
        }

        // The answer to the Withdraw question
        if (g_is_withdrawing)
        {
            g_is_withdrawing = FALSE;

            if ((msg == "Yes") && (llLinksetDataRead("$lock_status") != "1"))
            {
                add_report("Consent", "withdrawn (nothing is watched now)");
                llLinksetDataDelete("$spy_consent");
                llLinksetDataDelete("$spy_on");
                llListenRemove(g_menu_listener);
                send_message(llGetOwner(), "Spy is off. Your owners were told.");
            }
            else
            {
                open_dialog(id);
            }

            return;
        }

        // They took the consent back while this menu was open
        if (llLinksetDataRead("$spy_consent") != "1")
        {
            open_spy(id);
            return;
        }

        if (msg == "Back")
        {
            llListenRemove(g_menu_listener);
            llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
            return;
        }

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
        else if ((msg == "▶") || (msg == "◀"))
        {
            g_menu_page = (msg == "▶");
        }
        else if ((msg == "Withdraw") && (id == llGetOwner()))
        {
            if (llLinksetDataRead("$lock_status") == "1")
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "The collar is locked tight.", id);
            }
            else
            {
                g_is_withdrawing = TRUE;
                llDialog(
                    id,
                    "\nTake back your consent?\n\nSpy turns off and your owners are told. " +
                        "They need your consent again to turn it back on.",
                    ["Yes", "No"],
                    g_menu_channel
                );
                return;
            }
        }
        else if (msg == "My Reports")
        {
            list receivers = llParseString2List(llLinksetDataRead("$spy_to"), [","], []);
            integer index = llListFindList(receivers, [(string)id]);
            if (index == -1) receivers += [(string)id];
            else receivers = llDeleteSubList(receivers, index, index);
            llLinksetDataWrite("$spy_to", llDumpList2String(receivers, ","));
        }
        else if (llListFindList(WATCH_NAMES, [msg]) != -1)
        {
            change_watch(id, msg, -1);
        }

        open_dialog(id);
    }

    linkset_data(integer action, string name, string value)
    {
        if (action == LINKSETDATA_RESET)
        {
            // Everything was reset
            g_waiting_reports = "";
            remember_status();
            return;
        }

        if (llGetSubString(name, 0, 0) != "$") return;

        // An update saves the old HUD's data and restarts the scripts: start fresh
        if (name == "$ho_restart")
        {
            remember_status();
            return;
        }

        if (llLinksetDataRead("$ho_restart") == "1") return;

        if (name == "$collar_point")
        {
            // The collar said it was taken off
            if ((action == LINKSETDATA_DELETE) && (g_collar_worn == 1))
            {
                g_collar_worn = 0;
                if (is_watching(WATCH_DETACH)) add_report("Collar", "taken off");
            }
        }
        else if (name == "$set_home")
        {
            // A new Home: read it again without a report
            g_is_home = -1;
        }
        else if (name == "$lock_status")
        {
            if ((value == "1") != g_was_locked)
            {
                g_was_locked = !g_was_locked;
                g_report_lock = is_watching(WATCH_ACTIVITY);
            }
        }
        else if (name == "$welded")
        {
            if ((value == "1") != g_was_welded)
            {
                g_was_welded = !g_was_welded;

                if (is_watching(WATCH_ACTIVITY))
                {
                    if (g_was_welded) add_report("Weld", "welded");
                    else add_report("Weld", "unwelded (the collar is still locked)");
                }
            }
        }
        else if (name == "$leash_now")
        {
            // target|mode|rank|self|follow
            list parts = llParseStringKeepNulls(value, ["|"], []);
            string target = llList2String(parts, 0);
            if (target != g_old_leash_target)
            {
                if (is_watching(WATCH_ACTIVITY))
                {
                    string by_wearer = "";
                    if (llList2String(parts, 3) == "1") by_wearer = " (by the wearer)";

                    if (target == "")
                    {
                        if (g_was_following) add_report("Follow", "stopped");
                        else add_report("Leash", "unleashed");
                    }
                    else if (llList2String(parts, 4) == "1")
                    {
                        add_report("Follow", "following " + get_name_link((key)target) + by_wearer);
                    }
                    else if (llGetAgentSize((key)target) == ZERO_VECTOR)
                    {
                        add_report("Leash", "tied to " + get_object_text((key)target) + by_wearer);
                    }
                    else
                    {
                        add_report("Leash", "leashed to " + get_name_link((key)target) + by_wearer);
                    }
                }

                g_old_leash_target = target;
                g_was_following = (llList2String(parts, 4) == "1");
            }
        }
        else if (name == "$auth_users")
        {
            // Who was added, moved or removed
            if ((value != g_old_users) && is_watching(WATCH_ACTIVITY))
            {
                list old_users = llParseString2List(g_old_users, [","], []);
                list new_users = llParseString2List(value, [","], []);
                list role_names = ["blocked", "trust", "owner"];
                string changes;
                integer i;

                for (i = 1; i < llGetListLength(new_users); i += 2)
                {
                    string person = llList2String(new_users, i - 1);
                    integer old_index = llListFindList(old_users, [person]);
                    if (old_index == -1)
                    {
                        changes += " · " + get_name_link((key)person) + " added as " +
                            llList2String(role_names, llList2Integer(new_users, i));
                    }
                    else if (llList2String(old_users, old_index + 1) != llList2String(new_users, i))
                    {
                        changes += " · " + get_name_link((key)person) + " moved to " +
                            llList2String(role_names, llList2Integer(new_users, i));
                    }
                }

                for (i = 1; i < llGetListLength(old_users); i += 2)
                {
                    string person = llList2String(old_users, i - 1);
                    if (llListFindList(new_users, [person]) == -1)
                    {
                        changes += " · " + get_name_link((key)person) + " removed from " +
                            llList2String(role_names, llList2Integer(old_users, i));
                    }
                }

                if (changes != "") add_report("Access", llDeleteSubString(changes, 0, 2));
            }

            g_old_users = value;

            // Someone who is no longer an owner loses My Reports
            list receivers = llParseString2List(llLinksetDataRead("$spy_to"), [","], []);
            integer index = llGetListLength(receivers);
            while (index--)
            {
                if (llSubStringIndex("," + value + ",", "," + llList2String(receivers, index) + ",2,") == -1)
                {
                    receivers = llDeleteSubList(receivers, index, index);
                }
            }

            llLinksetDataWrite("$spy_to", llDumpList2String(receivers, ","));
        }
        else if (name == "$rlv_enabled")
        {
            if ((value != "0") != g_was_rlv_on)
            {
                g_was_rlv_on = !g_was_rlv_on;

                if (is_watching(WATCH_ACTIVITY))
                {
                    if (g_was_rlv_on) add_report("RLV", "turned back on in the collar");
                    else add_report("RLV", "turned off in the collar");
                }
            }
        }
        else if (name == "$relay_sources")
        {
            // Which devices took hold, and which let go
            list old_devices = llParseString2List(g_old_relay_devices, [","], []);
            list new_devices = llParseString2List(value, [","], []);
            integer i;

            for (i = 0; i < llGetListLength(new_devices); ++i)
            {
                string device = llList2String(new_devices, i);
                if (llListFindList(old_devices, [device]) == -1)
                {
                    g_relay_names += [device, llKey2Name((key)device)];

                    if (is_watching(WATCH_RELAY))
                    {
                        add_report(
                            "Relay",
                            "caught by " + get_object_text((key)device) + " at " + get_location_link()
                        );
                    }
                }
            }

            for (i = 0; i < llGetListLength(old_devices); ++i)
            {
                string device = llList2String(old_devices, i);
                integer name_index = llListFindList(g_relay_names, [device]);
                if ((llListFindList(new_devices, [device]) == -1) && (name_index != -1))
                {
                    if (is_watching(WATCH_RELAY))
                    {
                        add_report(
                            "Relay", "let go by '" + llList2String(g_relay_names, name_index + 1) + "'"
                        );
                    }

                    g_relay_names = llDeleteSubList(g_relay_names, name_index, name_index + 1);
                }
            }

            g_old_relay_devices = value;
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == SPY_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(llToLower(str), [" "], []);
            string watch_word = llList2String(words, 0);
            string value = llList2String(words, 1);
            integer index = llListFindList(
                ["home", "detach", "local", "login", "teleports", "activity", "relay", "sitting"],
                [watch_word]
            );

            if ((llLinksetDataRead("$spy_consent") != "1") ||
                (index == -1) ||
                ((value != "on") && (value != "off")))
            {
                open_spy(id);
            }
            else if (change_watch(id, llList2String(WATCH_NAMES, index), (value == "on")))
            {
                send_message(id, "Spy: " + llList2String(WATCH_NAMES, index) + " → " + value);
            }
        }
        else if (num == COLLAR_SYNC)
        {
            // Only a worn collar counts, not one lying on the ground
            if (llList2Integer(llGetObjectDetails(id, [OBJECT_ATTACHED_POINT]), 0))
            {
                if ((g_collar_worn != 1) && (llGetUnixTime() >= g_quiet_until) && is_watching(WATCH_DETACH))
                {
                    add_report("Collar", "put on");
                }

                g_collar_worn = 1;
            }
        }
        else if (num == RLV_CHECKED)
        {
            // The Login report waits for this
            if (g_arrival_report_time > llGetUnixTime() + 3)
            {
                g_arrival_report_time = llGetUnixTime() + 3;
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
}
