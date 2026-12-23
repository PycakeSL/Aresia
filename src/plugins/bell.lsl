// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  bell.lsl   (in-world name: "*bell")
//
//  A bell on the worn collar. It rings when the wearer starts or stops
//  moving, keeps ringing while they run, and rings when they bump into
//  something, when someone touches it, and (with Leash on) while they're
//  led. The collar plays the sound (collar.lsl), never the HUD.
//
//  A bell is a prim of the collar with $bell in its description.
//
//  Chat: bell on | off | show | hide | volume | sound | delay | leash | ring
//
//  Saved in linkset data:
//    $bell   on|sound|volume|set by rank|shown|delay|leash
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME      = "Bell";          // the button on the Plugins page
integer BELL_LINK        = 8800;            // this plugin's link number
string  DEFAULT_SETTINGS = "0|0|5|0|1||1";  // same order as $bell above
string  HELP_NOTECARD    = "~Bell_Help";

// Running
float DEFAULT_DELAY = 1.0;  // seconds between rings while running, and the pause after Ring
float MIN_DELAY     = 0.5;
float MAX_DELAY     = 5.0;
float DELAY_STEP    = 0.5;  // one press of Delay - or Delay +
float RUN_SPEED     = 4.0;  // metres per second. Walking is about 3, running 5

// Keys, bumps and touches
float   MIN_KEY_GAP   = 0.0;   // seconds, 0 = every key press rings
integer RING_ON_BUMP  = TRUE;
integer RING_ON_TOUCH = TRUE;  // also while the bell is off
float   TOUCH_WAIT    = 10.0;  // seconds before the same person's touch rings again

// Being led on the leash
float LEASH_CHECK_INTERVAL = 0.2;   // seconds between looks at the speed
float LEAD_START_SPEED     = 0.5;   // metres per second, faster is being led
float LEAD_STOP_SPEED      = 0.25;  // metres per second, slower has stopped
float KEY_PAUSE            = 1.0;   // seconds after a movement key that the leash doesn't ring
float MIN_LEASH_GAP        = 0.4;   // seconds between two leash rings
float RING_BUTTON_WAIT     = 2.0;   // seconds between two presses of Ring

integer MOVEMENT_KEYS = 63;  // forward, back, left, right, up and down added together

// The Sound menu, 9 at most, and the sounds in the same order
list SOUND_NAMES = ["Brass 1", "Silver 1", "Silver 2"];
list SOUND_KEYS = [
    "9a1f0d2e-0f32-21f7-7d83-1aeb428ace4a", "f8be56c4-28c8-3095-4b61-d425467eb2cb",
    "e0b061c0-9edd-6a49-cdd6-a197ab439391"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES AND CHANNELS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer COLLAR_CHANNEL = -48120128;  // the worn collar listens and answers here (same number in main.lsl and collar.lsl)
integer COLLAR_SYNC    = 6000;       // a collar was put on
integer CHAT_COMMAND   = 7000;       // "plugins" opens the Plugins page
integer LEASH_STATE    = 23274275;   // the leash changed, "" = not leashed
integer MEMORY_REPORT  = 9990;       // bytes to keep free, or "" to say the memory use
integer SAY_DENIED     = 9991;       // settings.lsl says these to id
integer SAY_ERROR      = 9993;
integer SAY_CHAT       = 9995;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$bell";

integer SETTING_ENABLED = 0;
integer SETTING_SOUND   = 1;  // a number in SOUND_NAMES, or a sound's UUID
integer SETTING_VOLUME  = 2;  // 1 to 10
integer SETTING_SET_BY  = 3;  // "2" = an owner, "0" = the wearer
integer SETTING_SHOWN   = 4;
integer SETTING_DELAY   = 5;  // tenths of a second, "" = DEFAULT_DELAY
integer SETTING_LEASH   = 6;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string NAME_LINK     = "secondlife:///app/agent/";  // + key + "/about": viewers show the person's name
string DIVIDER       = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
string NO_BELLS_TEXT = "There are no bells on the collar. A bell is a prim with $bell in its description.";
list EMPTY_BUTTONS = [
    "--", "--", "--",
    "--", "--", "--",
    "--", "--", "--",
    "--", "--", "--"
];

integer STAGE_MAIN  = 0;
integer STAGE_SOUND = 1;

// How the leash moves the wearer
integer PACE_UNKNOWN = -1;  // not looked yet
integer PACE_STILL   = 0;
integer PACE_LED     = 1;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;

// Ringing (the times are llGetTime())
integer g_is_active;         // on and worn
float   g_ring_delay;
float   g_last_ring_time;
float   g_quiet_until;       // keys and the leash don't ring before this
float   g_last_button_time;  // when Ring was pressed

// How the wearer moves
integer g_held_keys;
float   g_last_key_time;
integer g_leash_pace = -1;   // PACE_UNKNOWN

// Touches and the collar's bells
key     g_last_toucher;
float   g_last_touch_time;
integer g_bell_count = -1;  // -1 = the collar hasn't said yet
key     g_show_asker;       // pressed Show or Hide

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// Not before a new HUD has taken over from the old one.
send_to_collar(string msg)
{
    if (llGetAttached() && (llLinksetDataRead("$ho_done") != "1")) return;
    llRegionSayTo(llGetOwner(), COLLAR_CHANNEL, msg);
}

integer is_collar_worn()
{
    return (llList2Integer(
        llGetObjectDetails((key)llLinksetDataRead("$collar_key"), [OBJECT_ATTACHED_POINT]), 0
    ) != 0);
}

// Tenths of a second as "1.5 s".
string format_tenths(integer tenths)
{
    return (string)(tenths / 10) + "." + (string)(tenths % 10) + " s";
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS AND ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// One part of $bell.
string get_setting(integer index)
{
    list settings = llParseStringKeepNulls(llLinksetDataRead(DATA_SETTINGS), ["|"], []);
    if (llGetListLength(settings) <= index)
    {
        settings = llParseStringKeepNulls(DEFAULT_SETTINGS, ["|"], []);
    }

    return llList2String(settings, index);
}

save_setting(integer index, string value)
{
    list defaults = llParseStringKeepNulls(DEFAULT_SETTINGS, ["|"], []);
    list settings = defaults;
    string saved = llLinksetDataRead(DATA_SETTINGS);

    if (saved != "") settings = llParseStringKeepNulls(saved, ["|"], []);

    // An older version saved fewer parts: add the missing ones
    if (llGetListLength(settings) < llGetListLength(defaults))
    {
        settings += llDeleteSubList(defaults, 0, llGetListLength(settings) - 1);
    }

    llLinksetDataWrite(
        DATA_SETTINGS, llDumpList2String(llListReplaceList(settings, [value], index, index), "|")
    );
}

integer get_delay_tenths()
{
    if (get_setting(SETTING_DELAY) == "") return llRound(DEFAULT_DELAY * 10.0);
    return (integer)get_setting(SETTING_DELAY);
}

// The sound's place in SOUND_NAMES, or -1 for a custom UUID.
integer get_sound_index()
{
    string sound = get_setting(SETTING_SOUND);
    if (llStringLength(sound) == 36) return -1;
    if ((integer)sound >= llGetListLength(SOUND_NAMES)) return 0;

    return (integer)sound;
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
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Bell.", id);
        return FALSE;
    }

    integer number = (integer)value;
    string error_text = "";

    if ((setting == "on") || (setting == "off"))
    {
        save_setting(SETTING_ENABLED, (string)(setting == "on"));
    }
    else if ((setting == "show") || (setting == "hide"))
    {
        // The collar answers with how many bells it has
        if (!is_collar_worn())
        {
            error_text = "No collar is worn.";
        }
        else if (!g_bell_count)
        {
            error_text = NO_BELLS_TEXT;
        }
        else
        {
            save_setting(SETTING_SHOWN, (string)(setting == "show"));
            g_show_asker = id;
            send_to_collar("bell|" + get_setting(SETTING_SHOWN));
        }
    }
    else if (setting == "volume")
    {
        if ((number < 1) || (number > 10)) error_text = "Give a volume from 1 to 10.";
        else save_setting(SETTING_VOLUME, (string)number);
    }
    else if (setting == "delay")
    {
        // Seconds, to a tenth of a second
        number = llRound((float)value * 10.0);
        if ((number < llRound(MIN_DELAY * 10.0)) || (number > llRound(MAX_DELAY * 10.0)))
        {
            error_text = "Give a delay from " + format_tenths(llRound(MIN_DELAY * 10.0)) + " to " +
                format_tenths(llRound(MAX_DELAY * 10.0)) + ", like 1.5.";
        }
        else
        {
            save_setting(SETTING_DELAY, (string)number);
        }
    }
    else if (setting == "leash")
    {
        if ((value != "on") && (value != "off")) error_text = "Say bell leash on or bell leash off.";
        else save_setting(SETTING_LEASH, (string)(value == "on"));
    }
    else if (setting == "sound")
    {
        // A number (1 to 3), a name, or a sound's UUID
        integer sound_index = llListFindList(
            llParseString2List(llToLower(llDumpList2String(SOUND_NAMES, "|")), ["|"], []), [llToLower(value)]
        );
        if (((string)number == value) && (number >= 1) && (number <= llGetListLength(SOUND_NAMES)))
        {
            sound_index = number - 1;
        }

        if (sound_index != -1)
        {
            save_setting(SETTING_SOUND, (string)sound_index);
        }
        else if ((key)value)
        {
            save_setting(SETTING_SOUND, (string)((key)value));
        }
        else
        {
            error_text = "Say a sound's name or number (1 to " + (string)llGetListLength(SOUND_NAMES) +
                "), or a sound UUID.";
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
    update_ringing();

    // Play it once, so they hear the change
    if ((setting == "on") || (setting == "sound") || (setting == "volume")) play_ring();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// RINGING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

play_ring()
{
    string sound = get_setting(SETTING_SOUND);
    if (get_sound_index() != -1) sound = llList2String(SOUND_KEYS, get_sound_index());

    if (is_collar_worn())
    {
        send_to_collar("ring|" + sound + "|" + (string)((float)get_setting(SETTING_VOLUME) / 10.0));
    }
}

// A ring for something the wearer did. Running starts the Delay, so it rings at a steady pace.
ring_for_movement(integer is_running)
{
    g_last_ring_time = llGetTime();
    if (is_running) g_quiet_until = g_last_ring_time + g_ring_delay;
    play_ring();
}

// The Ring button. Tells the wearer who rang.
ring_for_person(key id)
{
    if (!is_collar_worn())
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, "No collar is worn: the bell only rings from the collar.", id);
        return;
    }

    if (llGetTime() < g_last_button_time + RING_BUTTON_WAIT) return;
    g_last_button_time = llGetTime();
    g_quiet_until = g_last_button_time + g_ring_delay;
    play_ring();

    if (id != llGetOwner())
    {
        send_message(llGetOwner(), NAME_LINK + (string)id + "/about rang your bell.");
    }
}

// Someone touched a bell. The same person has to wait TOUCH_WAIT before it rings for them again.
ring_for_touch(key toucher)
{
    float now = llGetTime();
    if ((toucher == g_last_toucher) && (now <= g_last_touch_time + TOUCH_WAIT)) return;

    g_last_toucher = toucher;
    g_last_touch_time = now;
    play_ring();

    if (toucher != llGetOwner())
    {
        send_message(
            llGetOwner(), NAME_LINK + (string)toucher + "/about is playing with the bell on your collar."
        );
    }
}

// Starts or stops watching the wearer: after a change in the settings, and when the HUD is put on.
update_ringing()
{
    g_is_active = ((get_setting(SETTING_ENABLED) == "1") && llGetAttached());
    g_ring_delay = (float)get_delay_tenths() / 10.0;
    g_held_keys = 0;
    watch_leash();

    if (g_is_active) llRequestPermissions(llGetOwner(), PERMISSION_TAKE_CONTROLS);
    else if (llGetPermissions() & PERMISSION_TAKE_CONTROLS) llReleaseControls();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// WATCHING THE WEARER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// How fast the wearer moves along the ground, in metres per second.
float get_ground_speed()
{
    vector velocity = llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_VELOCITY]), 0);
    return llVecMag(<velocity.x, velocity.y, 0.0>);
}

// On foot, with always-run on or that fast.
integer is_wearer_running()
{
    integer agent_info = llGetAgentInfo(llGetOwner());
    if (agent_info & (AGENT_FLYING | AGENT_SITTING)) return FALSE;

    return ((agent_info & AGENT_ALWAYS_RUN) || (get_ground_speed() > RUN_SPEED));
}

// Being led presses no keys, so while leashed a timer looks at how the wearer moves.
watch_leash()
{
    g_leash_pace = PACE_UNKNOWN;

    if (g_is_active && (get_setting(SETTING_LEASH) == "1") && (llLinksetDataRead("$leash_now") != ""))
    {
        llSetTimerEvent(LEASH_CHECK_INTERVAL);
    }
    else
    {
        llSetTimerEvent(0.0);
    }
}

integer get_leash_pace(float speed)
{
    integer agent_info = llGetAgentInfo(llGetOwner());
    if (agent_info & (AGENT_FLYING | AGENT_SITTING)) return PACE_STILL;

    integer was_led = (g_leash_pace == PACE_LED);
    if (agent_info & AGENT_IN_AIR) return was_led;  // a hop changes nothing
    if (was_led) return (speed > LEAD_STOP_SPEED);

    return (speed > LEAD_START_SPEED);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer = "Choose what to change.";
    list buttons = llListReplaceList(EMPTY_BUTTONS, ["Back"], 0, 0);
    string sound_name = "Custom";

    if (get_sound_index() != -1) sound_name = llList2String(SOUND_NAMES, get_sound_index());
    integer i;

    if (g_menu_stage == STAGE_MAIN)
    {
        string status = "Off";
        if (get_setting(SETTING_ENABLED) == "1")
        {
            status = "On · rings when " + llList2String(["the wearer moves", "you move"], id == llGetOwner());
        }

        if (!is_collar_worn()) status += " · no collar worn";
        string shown = llList2String(["✕", "✔"], get_setting(SETTING_SHOWN) == "1");
        if (!g_bell_count) shown = "no bells on the collar";
        description += "Plugins → Bell\n\n▸ Status → " + status +
            "\n  ↳ Sound → " + sound_name +
            "\n  ↳ Volume → " + get_setting(SETTING_VOLUME) + " / 10" +
            "\n  ↳ Delay → every " + format_tenths(get_delay_tenths()) + " while running" +
            "\n  ↳ Leash → " + llList2String(["✕ quiet", "✔ rings"], get_setting(SETTING_LEASH) == "1") +
            " while led" +
            "\n  ↳ Shown → " + shown;
        buttons = [
            "Back", "--", "Help",
            "Leash", llList2String(["Show", "Hide"], get_setting(SETTING_SHOWN) == "1"), llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1"),
            "Ring", "Delay -", "Delay +",
            "Sound", "Vol -", "Vol +"
        ];

        if (!can_change_settings(id))
        {
            buttons = llListReplaceList(
                llListReplaceList(EMPTY_BUTTONS, ["Back", "--", "Help"], 0, 2), ["Ring"], 6, 6
            );
            footer = "Only an owner can change the Bell. Ring rings it once.";
        }
    }
    else
    {
        description += "Bell → Sound\n\n  ↳ Sound → " + sound_name;
        footer = "Choose a sound to hear it. Custom: paste a sound's UUID.";
        buttons = llListReplaceList(buttons, ["Custom"], 2, 2);

        for (i = 0; (i < llGetListLength(SOUND_NAMES)) && (i < 9); ++i)
        {
            buttons = llListReplaceList(
                buttons,
                llList2List(SOUND_NAMES, i, i),
                llList2Integer([9, 10, 11, 6, 7, 8, 3, 4, 5], i),
                llList2Integer([9, 10, 11, 6, 7, 8, 3, 4, 5], i)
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
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)BELL_LINK);
        llListen(COLLAR_CHANNEL, "", NULL_KEY, "");

        update_ringing();
        if (is_collar_worn()) send_to_collar("bell|" + get_setting(SETTING_SHOWN));
    }

    attach(key id)
    {
        if (id)
        {
            update_ringing();
        }
        else
        {
            g_is_active = FALSE;
            llSetTimerEvent(0.0);
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with it off
            llLinksetDataDelete(DATA_SETTINGS);
            llResetScript();
        }
    }

    run_time_permissions(integer perms)
    {
        // The keys keep working as always
        if (perms & PERMISSION_TAKE_CONTROLS) llTakeControls(MOVEMENT_KEYS, TRUE, TRUE);
    }

    control(key id, integer held, integer key_changes)
    {
        integer has_changed = ((key_changes & MOVEMENT_KEYS) != 0);
        g_held_keys = held & MOVEMENT_KEYS;
        if (has_changed) g_last_key_time = llGetTime();
        if (!g_is_active || (llGetTime() <= g_quiet_until)) return;

        integer is_running = FALSE;
        if (held & (CONTROL_FWD | CONTROL_BACK)) is_running = is_wearer_running();

        if (is_running || (has_changed && (llGetTime() >= g_last_ring_time + MIN_KEY_GAP)))
        {
            ring_for_movement(is_running);
        }
    }

    collision_start(integer total_number)
    {
        if (g_is_active && RING_ON_BUMP) ring_for_movement(FALSE);
    }

    timer()
    {
        // The leash is off: stop looking until the next one
        integer is_leashed = (llLinksetDataRead("$leash_now") != "");
        if (!is_leashed) llSetTimerEvent(0.0);

        float now = llGetTime();
        float speed = get_ground_speed();
        integer old_pace = g_leash_pace;
        if (is_leashed) g_leash_pace = get_leash_pace(speed);
        else g_leash_pace = PACE_STILL;

        // The first look only learns, and the wearer's own steps ring in control
        if (old_pace == PACE_UNKNOWN) return;
        if (g_held_keys || (now <= g_last_key_time + KEY_PAUSE) || (now <= g_quiet_until)) return;

        if (g_leash_pace != old_pace)
        {
            // They started or stopped
            if (now >= g_last_ring_time + MIN_LEASH_GAP) ring_for_movement(FALSE);
        }
        else if ((g_leash_pace == PACE_LED) && (speed > RUN_SPEED) &&
            (now + 0.05 >= g_last_ring_time + g_ring_delay))
        {
            // Dragged at a run
            ring_for_movement(TRUE);
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == COLLAR_CHANNEL)
        {
            if (llGetOwnerKey(id) != llGetOwner()) return;
            list parts = llParseStringKeepNulls(msg, ["|"], []);
            string command = llList2String(parts, 0);
            if (command == "bells")
            {
                g_bell_count = (integer)llList2String(parts, 1);
                if (!g_bell_count)
                {
                    if (g_show_asker)
                    {
                        llMessageLinked(LINK_THIS, SAY_ERROR, NO_BELLS_TEXT, g_show_asker);
                    }
                }

                g_show_asker = NULL_KEY;
            }
            else if ((command == "touch") && (llList2String(parts, 2) == "bell") && RING_ON_TOUCH)
            {
                ring_for_touch((key)llList2String(parts, 1));
            }

            return;
        }

        if (!get_access_level(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can use the Bell.", id);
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
        else if (msg == "Ring")
        {
            ring_for_person(id);
        }
        else if (msg != "--")
        {
            if (!can_change_settings(id))
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change the Bell.", id);
            }
            else if (g_menu_stage != STAGE_MAIN)
            {
                if (msg == "Custom")
                {
                    llListenRemove(g_menu_listener);
                    g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                    llTextBox(
                        id,
                        "\n" + DIVIDER + "\n\n▸ Bell → Sound\n\n  ↳ Custom → any sound's UUID\n\n" +
                            DIVIDER +
                            "\nPaste the sound's UUID.",
                        g_menu_channel - 1
                    );
                    return;
                }

                change_setting(id, "sound", msg);
            }
            else if (msg == "Sound")
            {
                g_menu_stage = STAGE_SOUND;
            }
            else if ((msg == "Vol -") || (msg == "Vol +"))
            {
                integer volume = (integer)get_setting(SETTING_VOLUME) + 2 * (msg == "Vol +") - 1;
                if (volume < 1) volume = 1;
                if (volume > 10) volume = 10;
                change_setting(id, "volume", (string)volume);
            }
            else if ((msg == "Delay -") || (msg == "Delay +"))
            {
                integer tenths = get_delay_tenths() +
                    llRound(DELAY_STEP * 10.0) * (2 * (msg == "Delay +") - 1);
                if (tenths < llRound(MIN_DELAY * 10.0)) tenths = llRound(MIN_DELAY * 10.0);
                if (tenths > llRound(MAX_DELAY * 10.0)) tenths = llRound(MAX_DELAY * 10.0);
                change_setting(id, "delay", (string)((float)tenths / 10.0));
            }
            else if (msg == "Leash")
            {
                change_setting(id, "leash", llList2String(["on", "off"], get_setting(SETTING_LEASH) == "1"));
            }
            else
            {
                integer index = llListFindList(["Disable", "Enable", "Hide", "Show"], [msg]);
                if (index != -1)
                {
                    change_setting(id, llList2String(["off", "on", "hide", "show"], index), "");
                }
            }
        }

        open_dialog(id);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == BELL_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llDumpList2String(llDeleteSubList(words, 0, 0), " ");

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can use the Bell.", id
                );
            }
            else if (command == "ring")
            {
                ring_for_person(id);
            }
            else if (llListFindList(
                ["on", "off", "show", "hide", "volume", "sound", "delay", "leash"], [command]
            ) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, llToLower(value)))
            {
                send_message(id, "Bell → " + llStringTrim(command + " " + value, STRING_TRIM));
            }
        }
        else if (num == LEASH_STATE)
        {
            if ((str != "") && g_is_active && (get_setting(SETTING_LEASH) == "1"))
            {
                llSetTimerEvent(LEASH_CHECK_INTERVAL);
            }
        }
        else if (num == COLLAR_SYNC)
        {
            // A new collar: tell it to show or hide its bells, and it says how many it has
            g_bell_count = -1;
            send_to_collar("bell|" + get_setting(SETTING_SHOWN));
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
