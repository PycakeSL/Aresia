// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  collar.lsl
//
//  The only script in the worn collar. The rest is in the HUD, and tells
//  the collar what to do. This script does what has to happen on the collar
//  itself: touch, the lock, sounds, the leash particles, floating text, and
//  hiding.
//
//  What a part is for goes in its description:
//
//    $lock         only shows while the collar is locked.
//    $bell         shown or hidden by the Bell plugin, and rings.
//    $hovertext    the floating text is over this part.
//    $leash_point  the leash comes from this part.
//    $nohide       Hide leaves this part alone.
//
//  The collar listens to one HUD: the first one of the wearer that talks to
//  it, until that one is taken off.
//
//  From the HUD:
//    sync                      say hello again
//    lock|<0/1>|<RLV 0/1>      locked, and if RLV can be used
//    hide|<0/1>
//    sound|<uuid>|<volume>
//    ring|<uuid>|<volume>      a sound from the bell
//    bell|<0/1>                show the bells. The answer is bells|<how many>
//    leash|                    no leash
//    leash|<target>|<age>|<color>|<size>|<rate>|<count>|<gravity>|<texture>|<glow>|<ribbon 0/1>
//    text|                     no floating text
//    text|<color>|<text>
//    lift|<metres>|<who>       moves the $hovertext part up, or down below 0
//    ack|<toucher>             the HUD got the touch
//    pair|<HUD>                listen to that HUD from now on (an update)
//
//  To the HUD:
//    hello|<leash point's name>
//    touch|<toucher>           with |bell after it when a bell was touched
//    bells|<how many>
//    bye                       the collar was taken off
//
//  Saved in linkset data (the collar's own, not the HUD's):
//    $hidden, $bell_show       "1" = hidden, "1" = bells are shown
//    $hide:<link>, $tag:<link> how a part looked before it was hidden
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer USE_VISUALS = TRUE;  // FALSE leaves the $lock parts alone
string  LOCK_TAG    = "$lock";
string  BELL_TAG    = "$bell";
string  TEXT_TAG    = "$hovertext";
string  POINT_TAG   = "$leash_point";
string  NO_HIDE_TAG = "$nohide";

integer MAX_RINGING_PARTS = 1;      // 1 = a new ring stops the last one. More = that many at once
float   TOUCH_WAIT        = 3.0;    // seconds for the HUD to answer a touch
integer TEXT_EMPTY_LINES  = 8;      // under the text when it's over the collar itself, to be above the head
float   MAX_TEXT_DISTANCE = 1.0;    // metres from the middle of the collar
integer FREE_MEMORY       = 16000;  // bytes to keep free. Use more after a "Stack-Heap Collision"

integer COLLAR_CHANNEL = -48120128;  // the same as in the HUD's scripts

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

key     g_hud;      // the HUD this collar listens to
integer g_hud_listener;
key     g_toucher;  // waiting for the HUD's answer

integer g_is_locked;
integer g_can_use_rlv;
integer g_is_detach_blocked;

integer g_leash_link;     // the part the leash comes from
string  g_leash_link_name;
string  g_leash_message;  // the last one, to draw it again

list    g_ringing_links;
integer g_next_ring;
string  g_text_message;  // the last one, to show it again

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

integer is_hud_worn()
{
    return (llList2Integer(llGetObjectDetails(g_hud, [OBJECT_ATTACHED_POINT]), 0) != 0);
}

// To every HUD of the wearer while the own one isn't worn.
send_to_hud(string msg)
{
    key receiver = llGetOwner();
    if (is_hud_worn()) receiver = g_hud;
    llRegionSayTo(receiver, COLLAR_CHANNEL, msg);
}

send_hello()
{
    send_to_hud("hello|" + g_leash_link_name);
}

// Saves room: 0.5 is saved as 500.
string get_thousandths(float value)
{
    return (string)llRound(value * 1000.0);
}

set_memory_limit()
{
    // Memory use is only counted once every frame
    llSleep(0.2);
    integer memory_limit = llGetUsedMemory() + FREE_MEMORY;
    if (memory_limit > 65536) memory_limit = 65536;
    llSetMemoryLimit(memory_limit);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// PARTS OF THE COLLAR
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// An object of one part has number 0, more parts start at 1.
integer get_first_link()
{
    if (llGetNumberOfPrims() < 2) return 0;
    return 1;
}

integer get_last_link()
{
    integer count = llGetNumberOfPrims();
    if (count < 2) return 0;

    return count;
}

string get_description(integer link)
{
    return llList2String(llGetLinkPrimitiveParams(link, [PRIM_DESC]), 0);
}

// Shows or hides the parts with this tag, and gives how many there are. -1 only counts them.
integer show_tagged(string tag, integer should_show)
{
    integer count = 0;
    integer last_link = get_last_link();
    integer link;

    for (link = get_first_link(); link <= last_link; ++link)
    {
        if (llSubStringIndex(get_description(link), tag) != -1)
        {
            ++count;

            if ((should_show != -1) && (!is_hidden()))
            {
                // Every face gets its own transparency back, also with a PBR material
                integer faces = llGetLinkNumberOfSides(link);
                string data_key = "$tag:" + (string)link;
                string saved_text = llLinksetDataRead(data_key);
                list saved_alphas = llParseStringKeepNulls(saved_text, [","], []);
                list alphas = [];
                integer face;

                for (face = 0; face < faces; ++face)
                {
                    float alpha = llList2Float(llGetLinkPrimitiveParams(link, [PRIM_COLOR, face]), 1);
                    if (!should_show)
                    {
                        // An older version hid it already, so it's not known how it looked
                        if (alpha > 0.0) alphas += [get_thousandths(alpha)];
                        else alphas += [""];
                        llSetLinkAlpha(link, 0.0, face);
                        llSetLinkGLTFOverrides(
                            link,
                            face,
                            [
                                OVERRIDE_GLTF_BASE_ALPHA_MODE, PRIM_GLTF_ALPHA_MODE_BLEND,
                                OVERRIDE_GLTF_BASE_ALPHA, 0.0
                            ]
                        );
                    }
                    else
                    {
                        if (llList2String(saved_alphas, face) != "")
                        {
                            llSetLinkAlpha(link, (float)llList2String(saved_alphas, face) / 1000.0, face);
                        }
                        else if (alpha == 0.0)
                        {
                            llSetLinkAlpha(link, 1.0, face);
                        }

                        llSetLinkGLTFOverrides(
                            link, face, [OVERRIDE_GLTF_BASE_ALPHA_MODE, "", OVERRIDE_GLTF_BASE_ALPHA, ""]
                        );
                    }
                }

                // Hiding twice would save the hidden look
                if ((!should_show) && (saved_text == ""))
                {
                    llLinksetDataWrite(data_key, llDumpList2String(alphas, ","));
                }

                if (should_show) llLinksetDataDelete(data_key);
            }
        }
    }

    return count;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LOCK
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

show_lock_prims()
{
    if (USE_VISUALS) show_tagged(LOCK_TAG, g_is_locked);
}

apply_lock()
{
    show_lock_prims();

    if (g_is_locked && g_can_use_rlv)
    {
        llOwnerSay("@detach=n");
        g_is_detach_blocked = TRUE;
    }
    else if (g_is_detach_blocked)
    {
        llOwnerSay("@detach=y");
        g_is_detach_blocked = FALSE;
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BELL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Gives the number of bells. Leaves them alone until the plugin says something.
integer show_bell()
{
    string saved_state = llLinksetDataRead("$bell_show");
    integer should_show = -1;
    if (saved_state != "") should_show = (saved_state == "1");

    return show_tagged(BELL_TAG, should_show);
}

// The bells first. Not the collar itself, that plays the lock sounds.
find_ringing_links()
{
    list bells = [];
    list others = [];
    integer last_link = get_last_link();
    integer link;

    for (link = get_first_link(); link <= last_link; ++link)
    {
        if (llSubStringIndex(get_description(link), BELL_TAG) != -1) bells += [link];
        else if (link > 1) others += [link];
    }

    g_ringing_links = llList2List(bells + others, 0, MAX_RINGING_PARTS - 1);
    if (!llGetListLength(g_ringing_links)) g_ringing_links = [get_first_link()];
    g_next_ring = 0;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// HIDE AND SHOW
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer is_hidden()
{
    return (llLinksetDataRead("$hidden") == "1");
}

hide_all()
{
    // Hiding twice would save the hidden look
    if (is_hidden()) return;
    integer last_link = get_last_link();
    integer link;
    for (link = get_first_link(); link <= last_link; ++link)
    {
        if (llSubStringIndex(get_description(link), NO_HIDE_TAG) == -1)
        {
            integer faces = llGetLinkNumberOfSides(link);
            list looks = [];
            integer face;

            for (face = 0; face < faces; ++face)
            {
                list look = llGetLinkPrimitiveParams(
                    link, [PRIM_COLOR, face, PRIM_GLOW, face, PRIM_GLTF_BASE_COLOR, face]
                );
                string pbr_alpha = "";
                string pbr_mode = "";

                if (llGetListEntryType(look, 8) == TYPE_FLOAT)
                {
                    pbr_alpha = get_thousandths(llList2Float(look, 8));
                }

                if (llGetListEntryType(look, 9) == TYPE_INTEGER)
                {
                    pbr_mode = (string)llList2Integer(look, 9);
                }

                looks += [get_thousandths(llList2Float(look, 1)) + "|" +
                    get_thousandths(llList2Float(look, 2)) + "|" + pbr_alpha + "|" + pbr_mode];
            }

            llLinksetDataWrite("$hide:" + (string)link, llDumpList2String(looks, ","));

            llSetLinkAlpha(link, 0.0, ALL_SIDES);
            llSetLinkPrimitiveParamsFast(link, [PRIM_GLOW, ALL_SIDES, 0.0]);
            llSetLinkGLTFOverrides(
                link,
                ALL_SIDES,
                [OVERRIDE_GLTF_BASE_ALPHA_MODE, PRIM_GLTF_ALPHA_MODE_BLEND, OVERRIDE_GLTF_BASE_ALPHA, 0.0]
            );
        }
    }

    llLinksetDataWrite("$hidden", "1");
    show_text();
}

show_all()
{
    if (!is_hidden()) return;
    integer last_link = get_last_link();
    integer link;
    for (link = get_first_link(); link <= last_link; ++link)
    {
        string saved = llLinksetDataRead("$hide:" + (string)link);
        if (saved != "")
        {
            list faces = llParseStringKeepNulls(saved, [","], []);
            integer count = llGetListLength(faces);
            integer face;

            for (face = 0; face < count; ++face)
            {
                list look = llParseStringKeepNulls(llList2String(faces, face), ["|"], []);
                llSetLinkAlpha(link, (float)llList2String(look, 0) / 1000.0, face);
                llSetLinkPrimitiveParamsFast(link, [PRIM_GLOW, face, (float)llList2String(look, 1) / 1000.0]);

                string pbr_alpha = llList2String(look, 2);
                string pbr_mode = llList2String(look, 3);
                list overrides = [OVERRIDE_GLTF_BASE_ALPHA, ""];

                if (pbr_alpha != "")
                {
                    overrides = [OVERRIDE_GLTF_BASE_ALPHA, (float)pbr_alpha / 1000.0];
                }

                if (pbr_mode != "") overrides += [OVERRIDE_GLTF_BASE_ALPHA_MODE, (integer)pbr_mode];
                else overrides += [OVERRIDE_GLTF_BASE_ALPHA_MODE, ""];
                llSetLinkGLTFOverrides(link, face, overrides);
            }
        }
    }

    llLinksetDataDeleteFound("^\\$hide:", "");
    llLinksetDataWrite("$hidden", "0");

    // These can have changed while it was hidden
    show_lock_prims();
    show_bell();
    show_text();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Backwards, so the first part with the tag counts.
find_leash_point()
{
    g_leash_link = LINK_THIS;
    g_leash_link_name = llGetObjectName();
    integer last_link = get_last_link();
    integer link = last_link;
    while (link >= 1)
    {
        if (llSubStringIndex(get_description(link), POINT_TAG) != -1)
        {
            g_leash_link = link;
            g_leash_link_name = llGetLinkName(link);
        }

        --link;
    }
}

draw_leash()
{
    list parts = llParseStringKeepNulls(g_leash_message, ["|"], []);
    if (llList2String(parts, 1) == "")
    {
        llLinkParticleSystem(LINK_SET, []);
        return;
    }

    integer flags = PSYS_PART_FOLLOW_VELOCITY_MASK | PSYS_PART_TARGET_POS_MASK | PSYS_PART_FOLLOW_SRC_MASK;
    if ((integer)llList2String(parts, 10)) flags = flags | PSYS_PART_RIBBON_MASK;
    float glow = (float)llList2String(parts, 9);
    llLinkParticleSystem(
        g_leash_link,
        [
            PSYS_PART_MAX_AGE, (float)llList2String(parts, 2),
            PSYS_PART_FLAGS, flags,
            PSYS_PART_START_COLOR, (vector)llList2String(parts, 3),
            PSYS_PART_START_SCALE, (vector)llList2String(parts, 4),
            PSYS_SRC_PATTERN, PSYS_SRC_PATTERN_DROP,
            PSYS_SRC_BURST_RATE, (float)llList2String(parts, 5),
            PSYS_SRC_BURST_PART_COUNT, (integer)llList2String(parts, 6),
            PSYS_SRC_ACCEL, <0.0, 0.0, (float)llList2String(parts, 7)>,
            PSYS_SRC_TARGET_KEY, (key)llList2String(parts, 1),
            PSYS_SRC_TEXTURE, llList2String(parts, 8),
            PSYS_SRC_MAX_AGE, 0,
            PSYS_PART_START_GLOW, glow,
            PSYS_PART_END_GLOW, glow
        ]
    );
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// FLOATING TEXT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// -1 = there is none. A new description doesn't tell the script, so look every time.
integer find_text_link()
{
    integer last_link = get_last_link();
    integer link;
    for (link = get_first_link(); link <= last_link; ++link)
    {
        if (llSubStringIndex(get_description(link), TEXT_TAG) != -1) return link;
    }

    return -1;
}

show_text()
{
    llSetLinkPrimitiveParamsFast(LINK_SET, [PRIM_TEXT, "", ZERO_VECTOR, 0.0]);
    list parts = llParseStringKeepNulls(g_text_message, ["|"], []);

    // The text can have a "|" in it
    string text = llDumpList2String(llDeleteSubList(parts, 0, 1), "|");
    if (text == "") return;
    integer text_link = find_text_link();
    if (text_link == -1)
    {
        text_link = get_first_link();
        integer i;
        for (i = 0; i < TEXT_EMPTY_LINES; ++i)
        {
            text += "\n ";
        }
    }

    // Hidden with its part
    if (is_hidden() && (llSubStringIndex(get_description(text_link), NO_HIDE_TAG) == -1)) return;
    llSetLinkPrimitiveParamsFast(text_link, [PRIM_TEXT, text, (vector)llList2String(parts, 1), 1.0]);
}

// Never the collar itself: that would move all of it.
move_text(float distance, key person)
{
    integer text_link = find_text_link();
    string error = "The text can't go any farther from the collar.";

    if (text_link < 2)
    {
        error = "The arrows move the prim with $hovertext in its description, and the collar has none.";
    }
    else
    {
        // Straight up, however the collar is turned
        vector old_position = llList2Vector(llGetLinkPrimitiveParams(text_link, [PRIM_POS_LOCAL]), 0);
        vector new_position = old_position + <0.0, 0.0, distance> / llGetLocalRot();

        // When it's too far away already, it can only come closer
        if ((llVecMag(new_position) <= MAX_TEXT_DISTANCE) ||
            (llVecMag(new_position) < llVecMag(old_position)))
        {
            llSetLinkPrimitiveParamsFast(text_link, [PRIM_POS_LOCAL, new_position]);
            return;
        }
    }

    send_message(person, error);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_toucher = NULL_KEY;
        g_leash_message = "leash|";
        llLinkParticleSystem(LINK_SET, []);
        find_leash_point();
        find_ringing_links();
        show_bell();
        show_text();
        g_hud_listener = llListen(COLLAR_CHANNEL, "", NULL_KEY, "");
        send_hello();
        set_memory_limit();
    }

    attach(key id)
    {
        if (id)
        {
            // RLV forgets this when the collar comes off
            g_is_detach_blocked = FALSE;

            // The plugin sends it again
            g_text_message = "";
            show_text();
            send_hello();
            set_memory_limit();
        }
        else
        {
            send_to_hud("bye");
        }
    }

    on_rez(integer start_number)
    {
        // There is no attach event on the ground
        if (!llGetAttached()) send_hello();
    }

    touch_end(integer count)
    {
        g_toucher = llDetectedKey(0);

        // A bell that shows also rings
        string bell_text = "";
        if ((llSubStringIndex(get_description(llDetectedLinkNumber(0)), BELL_TAG) != -1) &&
            (llLinksetDataRead("$bell_show") != "0") &&
            (!is_hidden()))
        {
            bell_text = "|bell";
        }

        send_to_hud("touch|" + (string)g_toucher + bell_text);
        llSetTimerEvent(TOUCH_WAIT);
    }

    timer()
    {
        // The HUD didn't answer
        llSetTimerEvent(0.0);

        if (g_toucher != NULL_KEY)
        {
            send_message(g_toucher, "The menu can't open: the collar's HUD isn't worn.");
        }

        g_toucher = NULL_KEY;
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (llGetOwnerKey(id) != llGetOwner()) return;

        // Another HUD only counts when the own one isn't worn. On the ground every object of the wearer
        // does
        if ((id != g_hud) && llGetAttached())
        {
            if (is_hud_worn()) return;
            integer point = llList2Integer(llGetObjectDetails(id, [OBJECT_ATTACHED_POINT]), 0);
            if ((point < ATTACH_HUD_CENTER_2) || (point > ATTACH_HUD_BOTTOM_RIGHT)) return;
            g_hud = id;
        }

        list parts = llParseStringKeepNulls(msg, ["|"], []);
        string command = llList2String(parts, 0);
        if (command == "lock")
        {
            g_is_locked = (integer)llList2String(parts, 1);
            g_can_use_rlv = (integer)llList2String(parts, 2);
            apply_lock();
        }
        else if (command == "hide")
        {
            if ((integer)llList2String(parts, 1)) hide_all();
            else show_all();
        }
        else if (command == "sound")
        {
            llPlaySound((key)llList2String(parts, 1), (float)llList2String(parts, 2));
        }
        else if (command == "ring")
        {
            // Each ring from the next part
            if (!llGetListLength(g_ringing_links)) find_ringing_links();
            llLinkPlaySound(
                llList2Integer(g_ringing_links, g_next_ring),
                llList2String(parts, 1),
                (float)llList2String(parts, 2),
                SOUND_PLAY
            );
            g_next_ring = (g_next_ring + 1) % llGetListLength(g_ringing_links);
        }
        else if (command == "bell")
        {
            llLinksetDataWrite("$bell_show", llList2String(parts, 1));
            send_to_hud("bells|" + (string)show_bell());
        }
        else if (command == "leash")
        {
            g_leash_message = msg;
            draw_leash();
        }
        else if (command == "text")
        {
            g_text_message = msg;
            show_text();
        }
        else if (command == "lift")
        {
            move_text((float)llList2String(parts, 1), (key)llList2String(parts, 2));
        }
        else if (command == "ack")
        {
            if ((key)llList2String(parts, 1) == g_toucher)
            {
                llSetTimerEvent(0.0);
                g_toucher = NULL_KEY;
            }
        }
        else if (command == "sync")
        {
            send_hello();
        }
        else if (command == "pair")
        {
            // An update: the old HUD gives the collar to the new one
            g_hud = (key)llList2String(parts, 1);
            send_hello();
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with everything visible
            show_all();
            show_tagged(BELL_TAG, TRUE);
            llLinksetDataDeleteFound("^\\$hide:", "");
            llLinksetDataDelete("$hidden");
            llLinksetDataDelete("$bell_show");
            llResetScript();
        }

        if (change & CHANGED_LINK)
        {
            // The parts can have new numbers
            llLinkParticleSystem(LINK_SET, []);
            find_leash_point();
            find_ringing_links();
            show_bell();
            show_text();
            draw_leash();
            send_hello();
        }
    }
}
