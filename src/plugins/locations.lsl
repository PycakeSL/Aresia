// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System plugin  -  locations.lsl   (in-world name: "*locations")
//
//  Keeps the wearer out of places, or in them.
//
//    Mode         Block List: they can go anywhere but the places listed.
//                 Allow List: they can only go to the places listed.
//    Places       whole regions or single parcels.
//    Send Back    where they are teleported: the last allowed spot or Home.
//    With Owner   they can go anywhere while an owner is in the region.
//
//  Home's parcel (Settings → Set Home) is always allowed. In a place that
//  isn't allowed the wearer is told to leave, and after LEAVE_TIME seconds
//  RLV teleports them back. A leash, Park or sit by someone with a higher
//  rank keeps them where they are.
//
//  Chat: locations on | off | mode | add | remove | sendback | withowner
//
//  Saved in linkset data:
//    $locations       on|mode|send back|with owner|set by rank
//    $places          one place per line: kind|match|label
//                     kind r = region (its name), p = parcel (its key)
//    $locations_last  the last allowed spot: global position|region
//    $locations_to    the owners who get reports
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  PLUGIN_NAME         = "Locations";                 // the button on the Plugins page
integer LOCATIONS_LINK      = 8900;                        // this plugin's link number
float   CHECK_INTERVAL      = 5.0;                         // seconds between checks
integer LEAVE_TIME          = 10;                          // seconds to leave before the teleport back
integer MAX_TELEPORT_TRIES  = 3;
integer TELEPORT_RETRY_WAIT = 60;                          // seconds between tries
integer LOGIN_WAIT          = 40;                          // longest wait for the RLV check after a login
integer MAX_PLACES          = 30;
integer MAX_LABEL_LENGTH    = 22;                          // longer place names are cut on the Places page
string  TELEPORT_LIFTS      = "tploc,tplm,tplocal,unsit";  // the collar's own restrictions taken off for the teleport
string  DEFAULT_SETTINGS    = "0|0|0|1|0";                 // same order as $locations above
string  REPORT_NAME         = ":";                         // the name reports come from
string  HELP_NOTECARD       = "~Locations_Help";

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer RLV_FORCE     = 3002;      // rlv_core.lsl runs a command: "command|lifted restrictions|rank"
integer RLV_CHECKED   = 3004;      // the RLV check is done
integer CHAT_COMMAND  = 7000;      // "plugins" opens the Plugins page
integer MEMORY_REPORT = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED    = 9991;      // settings.lsl says these to id
integer SAY_ERROR     = 9993;
integer SAY_CHAT      = 9995;
integer SAY_IM        = 9994;      // an IM to id: name + "\n" + text
integer LEASH_SET     = 23274277;  // "" lets go of the leash

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SAVED DATA
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DATA_SETTINGS = "$locations";
string DATA_PLACES   = "$places";

integer SETTING_ENABLED    = 0;
integer SETTING_MODE       = 1;  // "0" = Block List, "1" = Allow List
integer SETTING_SEND_BACK  = 2;  // "0" = the last allowed spot, "1" = Home
integer SETTING_WITH_OWNER = 3;
integer SETTING_SET_BY     = 4;  // "2" = an owner, "0" = the wearer

// What get_place_status answers
integer PLACE_NOT_ALLOWED = 0;
integer PLACE_ALLOWED     = 1;
integer PLACE_WITH_OWNER  = 2;  // only allowed because an owner is here
integer PLACE_HOME        = 3;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_MAIN        = 0;
integer STAGE_PLACES      = 1;
integer STAGE_ONE_PLACE   = 2;
integer STAGE_TYPE_REGION = 3;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
integer g_first_shown;   // the first place on this page: 0, 6, 12 ...
integer g_chosen_place;  // its number on the list, from 0

// Somewhere they aren't allowed
integer g_ready_time;          // the checks wait until then after a login
integer g_is_not_allowed;
string  g_not_allowed_link;    // a map link to that place
integer g_next_teleport_time;  // 0 = none
integer g_teleport_tries;

// The last allowed spot
vector g_last_position;  // global, ZERO_VECTOR = not known
string g_last_region;

// Where Home's region is on the grid
string g_home_region;
vector g_home_corner;  // ZERO_VECTOR = not known yet
key    g_home_query;

// A region someone typed
key     g_region_query;
key     g_region_asker;
string  g_typed_region;
integer g_typed_in_menu;  // FALSE = it was a chat command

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

string shorten_text(string text, integer max_length)
{
    if (llStringLength(text) <= max_length) return text;
    return llGetSubString(text, 0, max_length - 2) + "…";
}

// Cuts the end off a text that is longer than max_bytes.
string fit_bytes(string text, integer max_bytes)
{
    string encoded = llStringToBase64(text);
    while (llStringLength(encoded) / 4 * 3 -
        (llGetSubString(encoded, -1, -1) == "=") -
        (llGetSubString(encoded, -2, -2) == "=") > max_bytes)
    {
        text = llDeleteSubString(text, -2, -1);
        encoded = llStringToBase64(text);
    }

    return text;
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
    string receivers = "," + llLinksetDataRead("$locations_to") + ",";
    integer minutes = (integer)llGetWallclock() / 60;
    string msg = REPORT_NAME + "\n" + get_name_link(llGetOwner()) + " · " +
        llGetSubString((string)(100 + minutes / 60), 1, 2) + ":" +
        llGetSubString((string)(100 + minutes % 60), 1, 2) + " SLT Locations → " + text;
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

// One part of $locations.
string get_setting(integer index)
{
    string saved = llLinksetDataRead(DATA_SETTINGS);
    if (saved == "") saved = DEFAULT_SETTINGS;

    return llList2String(llParseStringKeepNulls(saved, ["|"], []), index);
}

save_setting(integer index, string value)
{
    string saved = llLinksetDataRead(DATA_SETTINGS);
    if (saved == "") saved = DEFAULT_SETTINGS;
    llLinksetDataWrite(
        DATA_SETTINGS,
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
        llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Locations.", id);
        return FALSE;
    }

    string error_text = "";
    list places = llParseString2List(llLinksetDataRead(DATA_PLACES), ["\n"], []);

    if ((setting == "on") || (setting == "off"))
    {
        save_setting(SETTING_ENABLED, (string)(setting == "on"));
    }
    else if (setting == "mode")
    {
        if ((value != "allow") && (value != "block")) error_text = "Say mode allow or mode block.";
        else save_setting(SETTING_MODE, (string)(value == "allow"));
    }
    else if (setting == "sendback")
    {
        if ((value != "last") && (value != "home")) error_text = "Say sendback last or sendback home.";
        else save_setting(SETTING_SEND_BACK, (string)(value == "home"));
    }
    else if (setting == "withowner")
    {
        if ((value != "on") && (value != "off")) error_text = "Say withowner on or withowner off.";
        else save_setting(SETTING_WITH_OWNER, (string)(value == "on"));
    }
    else if (setting == "add")
    {
        // "parcel" or "region" is where the wearer is now. "=name" is a typed region
        string kind = "r";
        string label = llGetRegionName();
        if (llGetSubString(value, 0, 0) == "=") label = llGetSubString(value, 1, -1);
        string match = llToLower(label);
        if (value == "parcel")
        {
            list parcel = llGetParcelDetails(get_wearer_position(), [PARCEL_DETAILS_ID, PARCEL_DETAILS_NAME]);
            kind = "p";
            match = llList2String(parcel, 0);

            // "|" and line breaks separate the places, so they can't be in a name
            label = llDumpList2String(llParseString2List(llList2String(parcel, 1), ["|", "\n"], []), " ") +
                " · " + llGetRegionName();
        }
        else if ((value != "region") && (llGetSubString(value, 0, 0) != "="))
        {
            error_text = "Say add parcel, add region, or add region and a region's name.";
        }

        if (error_text == "")
        {
            if (llSubStringIndex(
                "\n" + llLinksetDataRead(DATA_PLACES), "\n" + kind + "|" + match + "|"
            ) != -1)
            {
                error_text = label + " is on the list already.";
            }
            else if (llGetListLength(places) >= MAX_PLACES)
            {
                error_text = "The list is full (" + (string)MAX_PLACES + " places). Remove one first.";
            }
            else
            {
                llLinksetDataWrite(
                    DATA_PLACES, llDumpList2String(places + [kind + "|" + match + "|" + label], "\n")
                );
            }
        }
    }
    else if (setting == "remove")
    {
        integer number = (integer)value;
        if ((number < 1) || (number > llGetListLength(places)))
        {
            error_text = "There's no place number " + value + ".";
        }
        else if (llGetListLength(places) == 1)
        {
            llLinksetDataDelete(DATA_PLACES);
        }
        else
        {
            llLinksetDataWrite(
                DATA_PLACES, llDumpList2String(llDeleteSubList(places, number - 1, number - 1), "\n")
            );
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

    if ((setting == "on") || (setting == "mode") || (setting == "add") || (setting == "remove"))
    {
        // The last allowed spot may not be allowed any more
        g_last_position = ZERO_VECTOR;
        g_last_region = "";
        llLinksetDataDelete("$locations_last");
    }

    if ((setting == "on") || (setting == "off"))
    {
        g_is_not_allowed = FALSE;
        g_next_teleport_time = 0;
        g_teleport_tries = 0;
        send_report("turned " + setting + " by " + get_name_link(id));
    }

    check_location();

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LOCATION CHECKS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Is the wearer allowed where they are? See the PLACE_ numbers.
integer get_place_status()
{
    string parcel = llList2String(llGetParcelDetails(get_wearer_position(), [PARCEL_DETAILS_ID]), 0);
    string home = llLinksetDataRead("$set_home");
    if ((home != "") && (parcel == llList2String(llParseStringKeepNulls(home, ["|"], []), 0)))
    {
        return PLACE_HOME;
    }

    string places = "\n" + llLinksetDataRead(DATA_PLACES);
    integer listed = ((llSubStringIndex(places, "\nr|" + llToLower(llGetRegionName()) + "|") != -1) ||
        (llSubStringIndex(places, "\np|" + parcel + "|") != -1));
    if (listed == (get_setting(SETTING_MODE) == "1")) return PLACE_ALLOWED;

    if (get_setting(SETTING_WITH_OWNER) == "1")
    {
        list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
        integer i;
        for (i = 1; i < llGetListLength(users); i += 2)
        {
            key person = (key)llList2String(users, i - 1);
            if ((llList2String(users, i) == "2") &&
                (person != llGetOwner()) &&
                llGetListLength(llGetObjectDetails(person, [OBJECT_POS])))
            {
                return PLACE_WITH_OWNER;
            }
        }
    }

    return PLACE_NOT_ALLOWED;
}

teleport_to(vector position)
{
    llMessageLinked(
        LINK_THIS,
        RLV_FORCE,
        "tpto:" + (string)position.x + "/" + (string)position.y + "/" + (string)position.z + "=force|" +
            TELEPORT_LIFTS + "|" + get_setting(SETTING_SET_BY),
        NULL_KEY
    );
}

// To the last allowed spot or Home. When one isn't known the other is used.
send_wearer_back()
{
    list home = llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], []);
    if (((get_setting(SETTING_SEND_BACK) == "0") || (llGetListLength(home) < 4)) &&
        (g_last_position != ZERO_VECTOR))
    {
        teleport_to(g_last_position);
        return;
    }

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

    teleport_to(g_home_corner + (vector)llList2String(home, 3));
}

check_location()
{
    integer now = llGetUnixTime();
    if ((get_setting(SETTING_ENABLED) != "1") || (!llGetAttached()))
    {
        g_is_not_allowed = FALSE;
        g_next_teleport_time = 0;
        g_teleport_tries = 0;
        return;
    }

    if (now < g_ready_time) return;
    integer place_status = get_place_status();
    integer has_rlv = ((llLinksetDataRead("$rlv_enabled") != "0") &&
        (llLinksetDataRead("$rlv_detected") == "1"));

    if (place_status)
    {
        // Remember this spot, unless it's only allowed because an owner is here
        if (place_status != PLACE_WITH_OWNER)
        {
            g_last_position = llGetRegionCorner() + get_wearer_position();

            if (llGetRegionName() != g_last_region)
            {
                g_last_region = llGetRegionName();
                llLinksetDataWrite("$locations_last", (string)g_last_position + "|" + g_last_region);
            }
        }

        if (g_is_not_allowed)
        {
            g_is_not_allowed = FALSE;
            g_next_teleport_time = 0;

            if (g_teleport_tries)
            {
                send_report("teleported back from " + g_not_allowed_link);
            }
            else if (place_status == PLACE_WITH_OWNER)
            {
                send_report("an owner is with them at " + g_not_allowed_link);
            }
            else
            {
                send_report("left " + g_not_allowed_link);
            }

            g_teleport_tries = 0;
        }

        return;
    }

    if (!g_is_not_allowed)
    {
        // They just got here: tell them to leave
        g_is_not_allowed = TRUE;
        g_not_allowed_link = get_location_link();
        g_next_teleport_time = now + LEAVE_TIME;
        string leave_text = " Leave now.";
        if (has_rlv)
        {
            leave_text = " Leave within " + (string)LEAVE_TIME + " seconds, or you'll be teleported back.";
        }

        send_message(
            llGetOwner(),
            "You aren't allowed here (" +
                llList2String(llGetParcelDetails(get_wearer_position(), [PARCEL_DETAILS_NAME]), 0) +
                " · " + llGetRegionName() + ")." + leave_text
        );
        send_report("went to " + g_not_allowed_link + ", where they aren't allowed");
    }

    if (g_next_teleport_time && (now >= g_next_teleport_time))
    {
        integer rank = (integer)get_setting(SETTING_SET_BY);

        // A leash of the same rank or higher holds them, and so does a Park, sit or capture of a higher
        // rank
        integer is_held = (((llLinksetDataRead("$leash_now") != "") &&
            ((integer)llList2String(
                llParseStringKeepNulls(llLinksetDataRead("$leash_now"), ["|"], []), 2
            ) >= rank)) ||
            ((llLinksetDataRead("$anim_park") != "") && ((integer)llLinksetDataRead("$anim_park") > rank)) ||
            ((llLinksetDataRead("$sit_seat") != "") && ((integer)llLinksetDataRead("$rank:sit") > rank)) ||
            ((llLinksetDataRead("$captured") != "") && (rank < 1)));

        if (!has_rlv)
        {
            g_next_teleport_time = 0;
            send_report("RLV is off: no teleport back");
        }
        else if ((g_last_position == ZERO_VECTOR) &&
            (llGetListLength(llParseStringKeepNulls(llLinksetDataRead("$set_home"), ["|"], [])) < 4))
        {
            g_next_teleport_time = 0;
            send_message(llGetOwner(), "There's nowhere to send you back to. Please leave this place.");
            send_report("nowhere to teleport them back to (no allowed spot yet, no Home)");
        }
        else if (!is_held)
        {
            g_next_teleport_time = now + TELEPORT_RETRY_WAIT;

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
                            "Locations is taking " + get_name_link(llGetOwner()) +
                                " back, so your leash was released."
                        );
                    }

                    send_report("their leash let go for the teleport");
                }

                send_message(llGetOwner(), "Teleporting you back.");
                send_wearer_back();
            }
            else
            {
                g_next_teleport_time = 0;
                send_report("couldn't teleport them back (" + (string)MAX_TELEPORT_TRIES + " tries)");
            }
        }
    }
}

// Checks if a typed region exists. It can be a name or a map link.
look_up_region(key id, string text, integer from_menu)
{
    list link_starts = ["/secondlife/", "/app/teleport/", "/app/region/", "secondlife://"];
    integer link_index = 0;
    integer position = -1;

    while ((link_index < 4) && (position == -1))
    {
        position = llSubStringIndex(text, llList2String(link_starts, link_index));
        ++link_index;
    }

    if (position != -1)
    {
        text = llUnescapeURL(llList2String(
            llParseStringKeepNulls(
                llGetSubString(
                    text, position + llStringLength(llList2String(link_starts, link_index - 1)), -1
                ),
                ["/"],
                []
            ),
            0
        ));
    }

    g_typed_region = llStringTrim(text, STRING_TRIM);
    g_region_asker = id;
    g_typed_in_menu = from_menu;

    if (g_typed_region == "")
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, "Type a region's name, or paste a map link to it.", id);
        if (from_menu) open_dialog(id);
        return;
    }

    g_region_query = llRequestSimulatorData(g_typed_region, DATA_SIM_STATUS);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_dialog(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    integer can_change = can_change_settings(id);
    string description = "\n" + DIVIDER + "\n\n▸ ";
    string footer = "Choose what to change.";
    list places = llParseString2List(llLinksetDataRead(DATA_PLACES), ["\n"], []);
    integer total = llGetListLength(places);
    list buttons = [
        "Back", "--", "Help",
        "--", "--", "--",
        "--", "--", "--",
        "--", "Places", "--"
    ];
    integer i;

    if (g_menu_stage == STAGE_ONE_PLACE)
    {
        // One place
        list place = llParseStringKeepNulls(llList2String(places, g_chosen_place), ["|"], []);
        if (g_chosen_place >= total)
        {
            g_menu_stage = STAGE_PLACES;
        }
        else
        {
            description += "Locations → Places → " + (string)(g_chosen_place + 1) + "\n\n  ↳ " +
                llList2String(["Region → ", "Parcel → "], llList2String(place, 0) == "p") +
                llList2String(place, 2);
            footer = "Remove takes it off the list.";
            buttons = [
                "Back", "--", "--",
                "--", "--", "Remove",
                "--", "--", "--",
                "--", "--", "--"
            ];
        }
    }

    if (g_menu_stage == STAGE_PLACES)
    {
        // The list of places, six on a page
        if (g_first_shown >= total) g_first_shown = (total - 1) / 6 * 6;
        if (g_first_shown < 0) g_first_shown = 0;
        integer pages = (total + 5) / 6;
        if (pages < 1) pages = 1;
        description += "Locations → Places · " + (string)(g_first_shown / 6 + 1) + " / " + (string)pages +
            "\n";
        list numbers = [];
        for (i = g_first_shown; (i < g_first_shown + 6) && (i < total); ++i)
        {
            list place = llParseStringKeepNulls(llList2String(places, i), ["|"], []);
            description += "\n  ↳ " + (string)(i - g_first_shown + 1) + " → " +
                shorten_text(llList2String(place, 2), MAX_LABEL_LENGTH);
            numbers += [(string)(i - g_first_shown + 1)];
        }

        if (!total) description += "\n  ↳ None yet.";

        while (llGetListLength(numbers) < 6)
        {
            numbers += ["--"];
        }

        if (!can_change) numbers = ["--", "--", "--", "--", "--", "--"];
        string previous_button = "--";
        string next_button = "--";
        if (g_first_shown > 0) previous_button = "◀";
        if (g_first_shown + 6 < total) next_button = "▶";
        buttons = ["Back", previous_button, next_button] + llList2List(numbers, 3, 5) +
            llList2List(numbers, 0, 2) + ["Add Parcel", "Add Region", "Type Region"];
        footer = "A number opens it. Add: where " +
            llList2String(["the wearer is", "you are"], id == llGetOwner()) + " now.";

        if (!can_change)
        {
            buttons = llListReplaceList(buttons, ["--", "--", "--"], 9, 11);
            footer = "Only an owner can change the places.";
        }
    }
    else if (g_menu_stage == STAGE_MAIN)
    {
        // The main page
        integer place_status = get_place_status();
        string status = "Off";
        if (get_setting(SETTING_ENABLED) == "1") status = "On";

        if ((llLinksetDataRead("$rlv_enabled") == "0") || (llLinksetDataRead("$rlv_detected") != "1"))
        {
            status += " · no RLV";
        }

        string here_text = llList2String(
            ["✕ not allowed", "✔ allowed", "✔ an owner is here", "✔ Home"], place_status
        );
        if (g_next_teleport_time > llGetUnixTime())
        {
            here_text += " · back in " + (string)(g_next_teleport_time - llGetUnixTime()) + " s";
        }

        description += "Plugins → Locations\n\n▸ Status → " + status +
            "\n  ↳ Mode → " +
            llList2String(["Block List", "Allow List"], get_setting(SETTING_MODE) == "1") +
            "\n  ↳ Places → " + (string)total +
            "\n  ↳ Send Back → " +
            llList2String(
                ["last allowed spot", "Home", "Home (not set)"],
                (get_setting(SETTING_SEND_BACK) == "1") * (1 + (llLinksetDataRead("$set_home") == ""))
            ) +
            "\n  ↳ With Owner → " + llList2String(["✕", "✔"], get_setting(SETTING_WITH_OWNER) == "1") +
            "\n▸ Here → " + here_text + "\n  ↳ " +
            shorten_text(
                llList2String(llGetParcelDetails(get_wearer_position(), [PARCEL_DETAILS_NAME]), 0), 18
            ) + " · " + shorten_text(llGetRegionName(), 20);
        string reports_button = "--";
        if ((get_access_level(id) == 2) && (id != llGetOwner()))
        {
            reports_button = "My Reports";
            description += "\n▸ My Reports → " +
                llList2String(
                    ["✕", "✔"],
                    llSubStringIndex(
                        "," + llLinksetDataRead("$locations_to") + ",", "," + (string)id + ","
                    ) != -1
                );
        }

        buttons = [
            "Back", "--", "Help",
            reports_button, "--", llList2String(["Enable", "Disable"], get_setting(SETTING_ENABLED) == "1"),
            "With Owner", "--", "--",
            "Mode", "Places", "Send Back"
        ];

        if (!can_change)
        {
            buttons = [
                "Back", "--", "Help",
                reports_button, "--", "--",
                "--", "--", "--",
                "--", "Places", "--"
            ];
            footer = "Only an owner can change Locations.";
        }
    }

    footer = "\n\n" + DIVIDER + "\n" + footer;
    string encoded_footer = llStringToBase64(footer);
    llDialog(
        id,
        fit_bytes(
            description,
            508 - (llStringLength(encoded_footer) / 4 * 3 -
                (llGetSubString(encoded_footer, -1, -1) == "=") -
                (llGetSubString(encoded_footer, -2, -2) == "="))
        ) + footer,
        buttons,
        g_menu_channel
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

        // The Plugins page and the chat commands find a plugin by these
        string plugin_id = llDeleteSubString(llGetScriptName(), 0, 0);
        llLinksetDataWrite("plugin_" + plugin_id, PLUGIN_NAME);
        llLinksetDataWrite("plugin_" + plugin_id + "_channel", (string)LOCATIONS_LINK);

        // The last allowed spot is kept through a reset
        list last_spot = llParseStringKeepNulls(llLinksetDataRead("$locations_last"), ["|"], []);
        g_last_position = (vector)llList2String(last_spot, 0);
        g_last_region = llList2String(last_spot, 1);
        llSetTimerEvent(CHECK_INTERVAL);
    }

    attach(key id)
    {
        // Worn: wait for the RLV check first
        if (id)
        {
            g_ready_time = llGetUnixTime() + LOGIN_WAIT;
            g_is_not_allowed = FALSE;
            g_next_teleport_time = 0;
            g_teleport_tries = 0;
        }
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with nothing set up
            llLinksetDataDeleteFound("^\\$locations", "");
            llLinksetDataDelete(DATA_PLACES);
            llResetScript();
        }

        if (change & (CHANGED_REGION | CHANGED_TELEPORT)) check_location();
    }

    timer()
    {
        check_location();
    }

    dataserver(key query_id, string data)
    {
        if (query_id == g_home_query)
        {
            g_home_corner = (vector)data;
            if (g_home_corner != ZERO_VECTOR) send_wearer_back();
        }
        else if (query_id == g_region_query)
        {
            // A typed region: "unknown" when it doesn't exist
            if (data == "unknown")
            {
                llMessageLinked(
                    LINK_THIS, SAY_ERROR, "There's no region named " + g_typed_region + ".", g_region_asker
                );
            }
            else if (change_setting(g_region_asker, "add", "=" + g_typed_region) && (!g_typed_in_menu))
            {
                send_message(g_region_asker, "Locations → added " + g_typed_region);
            }

            if (g_typed_in_menu) open_dialog(g_region_asker);
        }
    }

    listen(integer channel, string name, key id, string msg)
    {
        // Only the text box's answer while it's open, only buttons otherwise
        if ((channel == g_menu_channel - 1) != (g_menu_stage == STAGE_TYPE_REGION)) return;

        if (!get_access_level(id))
        {
            llMessageLinked(
                LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Locations.", id
            );
            return;
        }

        if (g_menu_stage == STAGE_TYPE_REGION)
        {
            g_menu_stage = STAGE_PLACES;

            if (can_change_settings(id))
            {
                look_up_region(id, msg, TRUE);
                return;
            }

            llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Locations.", id);
        }
        else if (msg == "Back")
        {
            if (g_menu_stage == STAGE_MAIN)
            {
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, CHAT_COMMAND, "plugins", id);
                return;
            }

            --g_menu_stage;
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
        else if (msg == "Places")
        {
            g_menu_stage = STAGE_PLACES;
            g_first_shown = 0;
        }
        else if (msg == "◀")
        {
            if (g_first_shown >= 6) g_first_shown -= 6;
        }
        else if (msg == "▶")
        {
            g_first_shown += 6;
        }
        else if ((msg == "My Reports") && (get_access_level(id) == 2) && (id != llGetOwner()))
        {
            list receivers = llParseString2List(llLinksetDataRead("$locations_to"), [","], []);
            integer index = llListFindList(receivers, [(string)id]);
            if (index == -1) receivers += [(string)id];
            else receivers = llDeleteSubList(receivers, index, index);
            llLinksetDataWrite("$locations_to", llDumpList2String(receivers, ","));
        }
        else if (msg == "--")
        {
        }
        else if (!can_change_settings(id))
        {
            llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Locations.", id);
        }
        else if (g_menu_stage == STAGE_PLACES)
        {
            if (msg == "Add Parcel")
            {
                change_setting(id, "add", "parcel");
            }
            else if (msg == "Add Region")
            {
                change_setting(id, "add", "region");
            }
            else if (msg == "Type Region")
            {
                g_menu_stage = STAGE_TYPE_REGION;
                llListenRemove(g_menu_listener);
                g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
                llTextBox(
                    id,
                    "\n" + DIVIDER + "\n\n▸ Locations → Places → Type Region\n\n" +
                        DIVIDER +
                        "\nType a region's name, or paste a map link to it.",
                    g_menu_channel - 1
                );
                return;
            }
            else if ((integer)msg)
            {
                g_chosen_place = g_first_shown + (integer)msg - 1;
                g_menu_stage = STAGE_ONE_PLACE;
            }
        }
        else if (g_menu_stage == STAGE_ONE_PLACE)
        {
            if (msg == "Remove")
            {
                change_setting(id, "remove", (string)(g_chosen_place + 1));
                g_menu_stage = STAGE_PLACES;
            }
        }
        else if ((msg == "Enable") || (msg == "Disable"))
        {
            change_setting(id, llList2String(["off", "on"], msg == "Enable"), "");
        }
        else if (msg == "Mode")
        {
            change_setting(id, "mode", llList2String(["allow", "block"], get_setting(SETTING_MODE) == "1"));
        }
        else if (msg == "Send Back")
        {
            change_setting(
                id, "sendback", llList2String(["home", "last"], get_setting(SETTING_SEND_BACK) == "1")
            );
        }
        else if (msg == "With Owner")
        {
            change_setting(
                id, "withowner", llList2String(["on", "off"], get_setting(SETTING_WITH_OWNER) == "1")
            );
        }

        open_dialog(id);
    }

    linkset_data(integer action, string name, string value)
    {
        if (action == LINKSETDATA_RESET)
        {
            // Everything was reset
            g_is_not_allowed = FALSE;
            g_next_teleport_time = 0;
            g_teleport_tries = 0;
            g_last_position = ZERO_VECTOR;
            g_last_region = "";
        }
        else if (name == "$set_home")
        {
            g_home_region = "";
        }
        else if (name == "$auth_users")
        {
            // Someone who is no longer an owner loses My Reports
            list receivers = llParseString2List(llLinksetDataRead("$locations_to"), [","], []);
            integer index = llGetListLength(receivers);
            while (index--)
            {
                if (llSubStringIndex("," + value + ",", "," + llList2String(receivers, index) + ",2,") == -1)
                {
                    receivers = llDeleteSubList(receivers, index, index);
                }
            }

            llLinksetDataWrite("$locations_to", llDumpList2String(receivers, ","));
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == LOCATIONS_LINK)
        {
            // "" from the Plugins page, or the words of a chat command
            list words = llParseString2List(str, [" "], []);
            string command = llToLower(llList2String(words, 0));
            string value = llDumpList2String(llDeleteSubList(words, 0, 0), " ");
            string lower_value = llToLower(value);

            if (!get_access_level(id))
            {
                llMessageLinked(
                    LINK_THIS, SAY_DENIED, "Only owners, trust and the wearer can see Locations.", id
                );
            }
            else if ((command == "add") && (llGetSubString(lower_value, 0, 6) == "region "))
            {
                // A region's name or map link is looked up first
                if (!can_change_settings(id))
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can change Locations.", id);
                }
                else
                {
                    look_up_region(id, llGetSubString(value, 7, -1), FALSE);
                }
            }
            else if (llListFindList(
                ["on", "off", "mode", "add", "remove", "sendback", "withowner"], [command]
            ) == -1)
            {
                g_menu_stage = STAGE_MAIN;
                open_dialog(id);
            }
            else if (change_setting(id, command, lower_value))
            {
                send_message(id, "Locations → " + llStringTrim(command + " " + value, STRING_TRIM));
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
