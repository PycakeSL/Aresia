// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  unwelder.lsl
//
//  A torch that takes the weld off a collar. It isn't part of the HUD: rez
//  it or wear it.
//
//  Click it and choose the wearer. Their HUD (main.lsl) says if you can: only
//  an owner can. Then the torch heats up and its flame grows, and at the end
//  the collar is unwelded. It stays locked.
//
//  You both have to stay close to it, or it cancels. Click it again to stop.
//
//  Only an unwelder made by the creator of the HUD works.
//
//  To the wearer's HUD:    unweld?|<who clicked>  can they?
//                          unweld|<who clicked>   do it
//  From the wearer's HUD:  unweld_ok, unweld_no
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer SELF_TIME  = 3600;  // seconds to unweld your own collar (3600 = an hour)
integer OTHER_TIME = 60;    // seconds to unweld someone else's

// The flame comes out of this part, in the direction of its blue arrow (Z)
string  FLAME_PART        = "Flame Point";
integer GLOW_FACE         = 0;    // the face of that part that lights up
float   FLAME_LENGTH      = 0.5;  // metres, at its biggest
vector  FLAME_START_COLOR = <1.0, 0.85, 0.45>;
vector  FLAME_END_COLOR   = <1.0, 0.18, 0.02>;
string  FLAME_TEXTURE     = "";   // "" = round dots

// UUIDs, or names of sounds in the unwelder. "" = none
string CLICK_SOUND  = "5390a017-0605-b5ad-d648-a1c73cef0492";
string HISS_SOUND   = "4f7e47a5-f3cd-d30c-8a07-2a3e7bdf3799";
float  CLICK_VOLUME = 0.8;
float  HISS_VOLUME  = 0.6;  // at the end, it starts softer

vector  TEXT_COLOR      = <1.0, 0.60, 0.25>;  // the time over the unwelder
float   SCAN_RANGE      = 5.0;                // metres to look for people, and how far they can go
integer MAX_NAME_LENGTH = 12;                 // longer names are cut, or the dialog gets too long
float   MENU_TIMEOUT    = 60.0;
float   ANSWER_TIME     = 5.0;                // seconds for the HUD to answer
float   BLAST_TIME      = 2.0;                // seconds of full flame at the end
integer MAX_MISSED      = 3;                  // seconds someone can be gone from the region

integer COLLAR_CHANNEL = -48120128;  // the same as in main.lsl

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// STAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer STAGE_IDLE       = 0;
integer STAGE_CHOOSING   = 1;  // the list is open
integer STAGE_ASKING     = 2;  // waiting for the HUD
integer STAGE_HEATING    = 3;
integer STAGE_FULL_FLAME = 4;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_stage;
integer g_menu_channel;
integer g_listener;

key    g_user;           // who clicked
list   g_nearby_people;  // in the order of the buttons
key    g_wearer;         // whose collar it is
string g_wearer_name;

// Heating up
integer g_total_time;
integer g_end_time;
integer g_missed;  // how many times someone wasn't found

// The torch
integer g_flame_link;
integer g_flame_size;  // 0 = off, 20 = full
integer g_is_hissing;
string  g_shown_text;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The object is called ":" for a moment, so a message starts with that.
send_message(key id, string msg)
{
    string own_name = llGetObjectName();
    llSetObjectName(":");
    llRegionSayTo(id, 0, msg);
    llSetObjectName(own_name);
}

string get_range_text()
{
    return (string)((integer)SCAN_RANGE) + " m";
}

string format_time(integer seconds)
{
    if (seconds > 60) return (string)((seconds + 59) / 60) + " minutes";
    if (seconds < 2) return "1 second";

    return (string)seconds + " seconds";
}

// 0 = close enough, 1 = too far away, 2 = not in the region.
integer get_distance_status(key id)
{
    list details = llGetObjectDetails(id, [OBJECT_POS]);
    if (details == []) return 2;

    return (llVecDist(llList2Vector(details, 0), llGetPos()) > SCAN_RANGE);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// TORCH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The part called FLAME_PART, or else the second part.
find_flame()
{
    integer count = llGetNumberOfPrims();
    g_flame_link = LINK_THIS;
    if (count > 1) g_flame_link = 2;
    integer i;
    for (i = count; i > 0; --i)
    {
        if (llGetLinkName(i) == FLAME_PART) g_flame_link = i;
    }
}

integer has_sound(string name)
{
    if (llGetInventoryType(name) == INVENTORY_SOUND) return TRUE;
    if ((key)name) return TRUE;

    return FALSE;
}

// Plays them without volume, so everyone has them when they are needed.
load_sounds()
{
    if (has_sound(CLICK_SOUND)) llTriggerSound(CLICK_SOUND, 0.0);
    if (has_sound(HISS_SOUND)) llTriggerSound(HISS_SOUND, 0.0);
}

light_torch()
{
    if (has_sound(CLICK_SOUND))
    {
        // llTriggerSound, because the hiss would cut off llPlaySound
        llTriggerSound(CLICK_SOUND, CLICK_VOLUME);
        llSleep(0.2);
    }

    if (has_sound(HISS_SOUND))
    {
        g_is_hissing = TRUE;
        llLoopSound(HISS_SOUND, 0.3 * HISS_VOLUME);
    }
}

set_flame(integer size)
{
    if (size == g_flame_size) return;
    g_flame_size = size;
    float strength = (float)size / 20.0;
    integer is_on = (size > 0);
    llSetLinkPrimitiveParamsFast(
        g_flame_link,
        [
            PRIM_POINT_LIGHT, is_on, <1.0, 0.45, 0.12>, 0.3 + 0.7 * strength, 1.5 + 2.5 * strength, 0.75,
            PRIM_FULLBRIGHT, GLOW_FACE, is_on,
            PRIM_GLOW, GLOW_FACE, 0.4 * strength
        ]
    );

    if (!is_on)
    {
        llLinkParticleSystem(g_flame_link, []);
        g_is_hissing = FALSE;
        llStopSound();
        return;
    }

    if (g_is_hissing) llAdjustSoundVolume(HISS_VOLUME * (0.3 + 0.7 * strength));

    // Fast and thin at the start, then wider and redder
    float age = 0.4;
    float speed = FLAME_LENGTH * (0.25 + 0.75 * strength) / age;
    llLinkParticleSystem(
        g_flame_link,
        [
            PSYS_PART_FLAGS,
            PSYS_PART_EMISSIVE_MASK | PSYS_PART_INTERP_COLOR_MASK | PSYS_PART_INTERP_SCALE_MASK | PSYS_PART_FOLLOW_VELOCITY_MASK,
            PSYS_SRC_PATTERN, PSYS_SRC_PATTERN_ANGLE_CONE,
            PSYS_SRC_ANGLE_BEGIN, 0.0,
            PSYS_SRC_ANGLE_END, 0.05 + 0.07 * strength,
            PSYS_SRC_BURST_RADIUS, 0.014,
            PSYS_SRC_BURST_RATE, 0.02,
            PSYS_SRC_BURST_PART_COUNT, 2 + (integer)(4.0 * strength),
            PSYS_SRC_BURST_SPEED_MIN, speed * 0.6,
            PSYS_SRC_BURST_SPEED_MAX, speed,
            PSYS_PART_MAX_AGE, age,
            PSYS_SRC_MAX_AGE, 0.0,
            PSYS_SRC_ACCEL, <0.0, 0.0, 0.8>,
            PSYS_SRC_TEXTURE, FLAME_TEXTURE,
            PSYS_PART_START_COLOR, FLAME_START_COLOR,
            PSYS_PART_END_COLOR, FLAME_END_COLOR,
            PSYS_PART_START_ALPHA, 0.8,
            PSYS_PART_END_ALPHA, 0.0,
            PSYS_PART_START_SCALE, <0.04, 0.06, 0.0>,
            PSYS_PART_END_SCALE, <0.05 + 0.09 * strength, 0.08 + 0.14 * strength, 0.0>,
            PSYS_PART_START_GLOW, 0.3,
            PSYS_PART_END_GLOW, 0.0,
            PSYS_PART_BLEND_FUNC_SOURCE, PSYS_PART_BF_SOURCE_ALPHA,
            PSYS_PART_BLEND_FUNC_DEST, PSYS_PART_BF_ONE
        ]
    );
}

show_text(string text)
{
    if (text == g_shown_text) return;
    g_shown_text = text;
    llSetText(text, TEXT_COLOR, 1.0);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The nearest 9. When it's worn, the wearer comes first, because the sensor doesn't find them.
open_list(integer count)
{
    g_nearby_people = [];
    if (llGetAttached()) g_nearby_people = [llGetOwner()];
    integer i;
    for (i = 0; i < count; ++i)
    {
        g_nearby_people += [llDetectedKey(i)];
    }

    count = llGetListLength(g_nearby_people);

    string description = "\n" + DIVIDER + "\n\n▸ Unwelder\n\n";
    list buttons = ["Close", "--", "--"];

    for (i = 0; i < 9; ++i)
    {
        if (i < count)
        {
            description += "  ↳ " + (string)(i + 1) + " → " +
                llGetSubString(llGetDisplayName(llList2Key(g_nearby_people, i)), 0, MAX_NAME_LENGTH - 1) +
                "\n";
            buttons += [(string)(i + 1)];
        }
        else
        {
            buttons += ["--"];
        }
    }

    description += "\n" + DIVIDER + "\nChoose whose collar to unweld.";

    // Cut the text to what fits in a dialog
    string encoded = llStringToBase64(description);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > 508)
    {
        description = llDeleteSubString(description, -2, -1);
        encoded = llStringToBase64(description);
    }

    load_sounds();
    g_stage = STAGE_CHOOSING;
    llListenRemove(g_listener);
    g_listener = llListen(g_menu_channel, "", g_user, "");
    llSetTimerEvent(MENU_TIMEOUT);
    llDialog(g_user, description, buttons, g_menu_channel);
}

open_stop_menu(key id)
{
    llListenRemove(g_listener);
    g_listener = llListen(g_menu_channel, "", id, "");
    llDialog(
        id,
        "\n" + DIVIDER + "\n\n▸ Unwelder\n\n  ↳ Unwelding → " +
            llGetSubString(g_wearer_name, 0, MAX_NAME_LENGTH - 1) +
            "\n  ↳ Time left → " + format_time(g_end_time - llGetUnixTime()) + "\n\n" + DIVIDER +
            "\nStop unwelding?",
        ["Close", "--", "Stop"],
        g_menu_channel
    );
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UNWELDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

stop_unwelding()
{
    g_stage = STAGE_IDLE;
    llSetTimerEvent(0.0);
    llListenRemove(g_listener);
    g_listener = 0;
    set_flame(0);
    show_text("");
}

start_unwelding()
{
    llListenRemove(g_listener);
    g_listener = 0;
    g_total_time = OTHER_TIME;
    if (g_user == g_wearer) g_total_time = SELF_TIME;
    if (g_total_time < 1) g_total_time = 1;
    g_missed = 0;
    g_stage = STAGE_HEATING;
    find_flame();
    light_torch();
    g_end_time = llGetUnixTime() + g_total_time;
    update_heating();
    llSetTimerEvent(1.0);

    if (g_user == g_wearer)
    {
        send_message(
            g_user,
            "Unwelding your own collar takes " + format_time(g_total_time) + ". Stay within " +
                get_range_text() + " of the unwelder, or it cancels. Click it again to stop."
        );
    }
    else
    {
        send_message(
            g_user,
            "Unwelding " + g_wearer_name + "'s collar takes " + format_time(g_total_time) +
                ". Both of you have to stay within " + get_range_text() +
                " of the unwelder, or it cancels. Click it again to stop."
        );
    }
}

// The flame grows to three quarters. The last bit is for the end.
update_heating()
{
    integer seconds_left = g_end_time - llGetUnixTime();
    set_flame(3 + 12 * (g_total_time - seconds_left) / g_total_time);
    show_text("Unwelding " + g_wearer_name + "\n" + format_time(seconds_left) + " left");
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        // It can have been burning when it was taken or reset
        find_flame();
        g_flame_size = -1;
        g_shown_text = "-";
        stop_unwelding();
    }

    on_rez(integer start_number)
    {
        llResetScript();
    }

    touch_start(integer count)
    {
        key id = llDetectedKey(0);
        if (g_stage == STAGE_HEATING)
        {
            if ((id == g_user) || (id == llGetOwner()))
            {
                open_stop_menu(id);
            }
            else if (id == g_wearer)
            {
                send_message(
                    id,
                    "It's busy unwelding your collar: " + format_time(g_end_time - llGetUnixTime()) + " left."
                );
            }
            else
            {
                send_message(
                    id,
                    "It's busy unwelding " + g_wearer_name + "'s collar: " +
                        format_time(g_end_time - llGetUnixTime()) + " left."
                );
            }

            return;
        }

        if (g_stage > STAGE_CHOOSING) return;

        if (get_distance_status(id))
        {
            send_message(id, "Come within " + get_range_text() + " of the unwelder first.");
            return;
        }

        g_user = id;
        llSensor("", NULL_KEY, AGENT, SCAN_RANGE, PI);
    }

    sensor(integer count)
    {
        // Someone was chosen from the old list in the meantime
        if (g_stage > STAGE_CHOOSING) return;
        open_list(count);
    }

    no_sensor()
    {
        if (g_stage > STAGE_CHOOSING) return;
        if (llGetAttached()) open_list(0);
        else send_message(g_user, "Nobody is nearby.");
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == COLLAR_CHANNEL)
        {
            // The HUD's answer. When it's no, the HUD said why
            if ((g_stage != STAGE_ASKING) || (llGetOwnerKey(id) != g_wearer)) return;
            if (msg == "unweld_ok") start_unwelding();
            else if (msg == "unweld_no") stop_unwelding();
            return;
        }

        llListenRemove(g_listener);
        g_listener = 0;

        if (g_stage == STAGE_HEATING)
        {
            if (msg == "Stop")
            {
                stop_unwelding();
                send_message(g_user, "Stopped. The collar is still welded.");
                if (id != g_user) send_message(id, "Stopped. The collar is still welded.");
            }
            else if (msg == "--")
            {
                open_stop_menu(id);
            }

            return;
        }

        stop_unwelding();

        if (msg == "--")
        {
            // A blank button looks around again
            g_user = id;
            llSensor("", NULL_KEY, AGENT, SCAN_RANGE, PI);
            return;
        }

        integer choice = (integer)msg - 1;
        if (choice < 0 || choice >= llGetListLength(g_nearby_people)) return;
        g_user = id;
        g_wearer = llList2Key(g_nearby_people, choice);
        g_wearer_name = llGetDisplayName(g_wearer);

        // Ask first, so nobody waits an hour for a no
        g_stage = STAGE_ASKING;
        g_listener = llListen(COLLAR_CHANNEL, "", NULL_KEY, "");
        llSetTimerEvent(ANSWER_TIME);
        llRegionSayTo(g_wearer, COLLAR_CHANNEL, "unweld?|" + (string)g_user);
    }

    timer()
    {
        if (g_stage == STAGE_HEATING)
        {
            // Too far away cancels at once. Gone from the region can be a slow teleport
            integer status = get_distance_status(g_wearer);
            integer is_wearer_gone = (status != 0);
            if (!is_wearer_gone) status = get_distance_status(g_user);

            if (status)
            {
                ++g_missed;
                if ((status == 2) && (g_missed < MAX_MISSED)) return;
                stop_unwelding();
                string for_user = "You";
                string for_wearer = "You";
                if (is_wearer_gone && (g_user != g_wearer)) for_user = g_wearer_name;

                if (!is_wearer_gone)
                {
                    for_wearer = "secondlife:///app/agent/" + (string)g_user + "/about";
                }

                send_message(
                    g_user,
                    "Unwelding cancelled: " + for_user + " went more than " + get_range_text() +
                        " from the unwelder. The collar is still welded."
                );

                if (g_user != g_wearer)
                {
                    send_message(
                        g_wearer,
                        "Unwelding cancelled: " + for_wearer + " went more than " + get_range_text() +
                            " from the unwelder. Your collar is still welded."
                    );
                }

                return;
            }

            g_missed = 0;

            if (llGetUnixTime() < g_end_time)
            {
                update_heating();
                return;
            }

            // Ready. The HUD looks at everything again and says the result
            g_stage = STAGE_FULL_FLAME;
            llListenRemove(g_listener);
            g_listener = 0;
            show_text("");
            set_flame(20);
            llSetTimerEvent(BLAST_TIME);
            llRegionSayTo(g_wearer, COLLAR_CHANNEL, "unweld|" + (string)g_user);
            return;
        }

        // Nobody chose anything, the HUD didn't answer, or the full flame is done
        integer was_asking = (g_stage == STAGE_ASKING);
        stop_unwelding();

        if (was_asking && (g_user == g_wearer))
        {
            send_message(g_user, "No answer. You may not be wearing the collar's HUD.");
        }
        else if (was_asking)
        {
            send_message(g_user, "No answer. " + g_wearer_name + " may not be wearing the collar's HUD.");
        }
    }
}
