// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  rlv_except.lsl
//
//  The Exceptions menu (RLV → Exceptions): who gets through the wearer's
//  restrictions, and with what. Someone can still send the wearer IMs, for
//  example, while Restrictions blocks IMs.
//
//    Owner   every owner on the access list
//    Trust   everyone on Trust
//    Custom  chosen people, each with exceptions of their own
//
//  Owners can use it, and the wearer while the collar doesn't hold them.
//  Someone who is blocked gets no exceptions.
//
//  Saved in linkset data:
//    $ex_primary, $ex_secondary  what Owner and Trust get: one bit for each
//                                of the EXCEPTIONS
//    $ex_custom                  uuid,bits,uuid,bits,...
//    rlv_req:except              the RLV commands for rlv_core.lsl
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer DEFAULT_OWNER_BITS = 255;
integer DEFAULT_TRUST_BITS = 252;
integer MAX_CUSTOM         = 12;
float   CHECK_TIMEOUT      = 15.0;
list EXCEPTIONS = [
    "Force TP", "accepttp",
    "Accept TP requests", "accepttprequest",
    "Receive TP offers", "tplure",
    "Send IMs", "sendim",
    "Start IMs", "startim",
    "Receive IMs", "recvim",
    "Hear chat", "recvchat",
    "See emotes", "recvemote"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ACCESS_CHANGED            = 2004;      // the access list changed
integer RLV_MENU                  = 3000;      // opens the RLV menu
integer EXCEPTIONS_MENU           = 3200;      // opens this menu
integer REFRESH_BASE_RESTRICTIONS = 83282041;  // rlv_core.lsl sends the restrictions again
integer MEMORY_REPORT             = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                = 9991;      // settings.lsl says these to id
integer SAY_ERROR                 = 9993;
integer SAY_CHAT                  = 9995;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ROLE_TRUST = 1;
integer ROLE_OWNER = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string  DIVIDER        = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
integer USERS_PER_PAGE = 6;
integer MAX_NEARBY     = 6;

integer STAGE_MAIN       = 0;
integer STAGE_EXCEPTIONS = 1;
integer STAGE_CUSTOM     = 2;
integer STAGE_REMOVE     = 3;
integer STAGE_ADD        = 4;
integer STAGE_UUID       = 5;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The menu
integer g_menu_channel;   // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;
integer g_page;
string  g_target_group;   // "primary", "secondary" or a person's UUID
list    g_nearby_people;  // in the order of the Add menu

// Looking if a typed UUID is a person
integer g_is_checking;
key     g_check_query;
string  g_check_person;
key     g_check_user;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// Tells someone they can't do that (settings.lsl says it).
send_denied(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_DENIED, msg, id);
}

// Tells someone something went wrong (settings.lsl says it).
send_error(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_ERROR, msg, id);
}

vector get_wearer_position()
{
    return llList2Vector(llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0);
}

report_memory(string keep_free)
{
    if (keep_free != "")
    {
        integer memory_limit = llGetUsedMemory() + (integer)keep_free;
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

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer is_owner(key id)
{
    list users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
    integer index = llListFindList(users, [(string)id]);
    if (index == -1) return FALSE;

    return ((integer)llList2String(users, index + 1) == ROLE_OWNER);
}

integer can_change_exceptions(key id)
{
    if (id != llGetOwner()) return is_owner(id);
    if (llLinksetDataRead("$lock_status") != "1") return TRUE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return TRUE;

    return (llSubStringIndex(users, ",2,") == -1 &&
        (llLinksetDataRead("$auth_public") != "1" || llLinksetDataRead("$rank:lock") == "") &&
        llLinksetDataRead("$captured") == "");
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EXCEPTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// [uuid, bits, uuid, bits, ...]
list get_custom_list()
{
    return llParseString2List(llLinksetDataRead("$ex_custom"), [","], []);
}

integer get_bits(string group)
{
    if (group == "primary") return (integer)llLinksetDataRead("$ex_primary");
    if (group == "secondary") return (integer)llLinksetDataRead("$ex_secondary");
    list custom = get_custom_list();
    integer index = llListFindList(custom, [group]);
    if (index == -1) return 0;

    return (integer)llList2String(custom, index + 1);
}

save_bits(string group, integer bits)
{
    if (group == "primary")
    {
        llLinksetDataWrite("$ex_primary", (string)bits);
    }
    else if (group == "secondary")
    {
        llLinksetDataWrite("$ex_secondary", (string)bits);
    }
    else
    {
        list custom = get_custom_list();
        integer index = llListFindList(custom, [group]);
        if (index != -1)
        {
            custom = llListReplaceList(custom, [(string)bits], index + 1, index + 1);
            llLinksetDataWrite("$ex_custom", llDumpList2String(custom, ","));
        }
    }
}

integer count_exceptions(integer bits)
{
    integer count = 0;
    integer i;
    for (i = 0; i < 8; ++i)
    {
        if (bits & (1 << i)) ++count;
    }

    return count;
}

string get_commands(string person, integer bits)
{
    if (person == (string)llGetOwner()) return "";
    string commands = "";
    integer i;
    for (i = 0; i < 8; ++i)
    {
        if (bits & (1 << i))
        {
            commands += "," + llList2String(EXCEPTIONS, i * 2 + 1) + ":" + person + "=add";
        }
    }

    return commands;
}

// Makes the RLV commands from the access list and the custom people.
apply_exceptions()
{
    // The lists need the room. The next MEMORY_REPORT lowers it again
    llSetMemoryLimit(65536);
    integer owner_bits = (integer)llLinksetDataRead("$ex_primary");
    integer trust_bits = (integer)llLinksetDataRead("$ex_secondary");
    string commands = "";

    string user_text = llLinksetDataRead("$auth_users");
    list users = llParseString2List(user_text, [","], []);
    integer count = llGetListLength(users);
    integer i;

    for (i = 0; i < count; i += 2)
    {
        integer role = (integer)llList2String(users, i + 1);
        if (role == ROLE_OWNER) commands += get_commands(llList2String(users, i), owner_bits);
        else if (role == ROLE_TRUST) commands += get_commands(llList2String(users, i), trust_bits);
    }

    users = [];
    user_text = "," + user_text + ",";

    list custom = get_custom_list();
    count = llGetListLength(custom);
    for (i = 0; i < count; i += 2)
    {
        string person = llList2String(custom, i);

        // Not for someone who is blocked
        if (llSubStringIndex(user_text, "," + person + ",0,") == -1)
        {
            commands += get_commands(person, (integer)llList2String(custom, i + 1));
        }
    }

    if (commands != "") commands = llDeleteSubString(commands, 0, 0);

    if (commands != llLinksetDataRead("rlv_req:except"))
    {
        llLinksetDataWrite("rlv_req:except", commands);
        llMessageLinked(LINK_THIS, REFRESH_BASE_RESTRICTIONS, "", NULL_KEY);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

open_listener(key id)
{
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
}

close_menu()
{
    llListenRemove(g_menu_listener);
    g_menu_listener = 0;
}

open_main_menu(key id)
{
    open_listener(id);
    g_menu_stage = STAGE_MAIN;
    string description = "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Exceptions\n\n" +
        "▸ Enabled\n" +
        "  ↳ Owners → " + (string)count_exceptions(get_bits("primary")) + " / 8\n" +
        "  ↳ Trust → " + (string)count_exceptions(get_bits("secondary")) + " / 8\n" +
        "  ↳ Custom Users → " + (string)(llGetListLength(get_custom_list()) / 2) + "\n\n" +
        DIVIDER + "\n" +
        "Choose who to set exceptions for.";
    llDialog(id, description, [
        "Back", "--", "--",
        "--", "--", "--",
        "Owner", "Trust", "Custom",
        "--", "--", "--"
    ], g_menu_channel);
}

open_exceptions_menu(key id)
{
    open_listener(id);
    g_menu_stage = STAGE_EXCEPTIONS;

    string title = "Owners";
    if (g_target_group == "secondary") title = "Trust";
    else if (g_target_group != "primary") title = "secondlife:///app/agent/" + g_target_group + "/about";

    integer bits = get_bits(g_target_group);
    string description = "\n" + DIVIDER + "\n\n" + "▸ " + title + "\n\n";
    list buttons = ["Back", "--", "--"];
    integer i;

    for (i = 0; i < 8; ++i)
    {
        description += (string)(i + 1) + " → " + llList2String(EXCEPTIONS, i * 2) + "\n";
        string circle = "○";
        if (bits & (1 << i)) circle = "●";
        buttons += [(string)(i + 1) + " " + circle];
    }

    buttons += ["--"];
    description += "\n" + DIVIDER + "\n" +
        "○ → Exception is off\n" +
        "● → Exception is on";
    llDialog(id, description, buttons, g_menu_channel);
}

// Also the Remove menu, where a number removes the person.
open_custom_menu(key id)
{
    open_listener(id);
    if (g_menu_stage != STAGE_REMOVE) g_menu_stage = STAGE_CUSTOM;

    list custom = get_custom_list();
    integer total = llGetListLength(custom) / 2;
    integer pages = (total + USERS_PER_PAGE - 1) / USERS_PER_PAGE;

    if (pages < 1) pages = 1;
    if (g_page >= pages) g_page = pages - 1;
    if (g_page < 0) g_page = 0;

    list buttons = ["Back", "--", "--", "+ Add", "- Remove", "--"];
    if (g_menu_stage == STAGE_REMOVE) buttons = ["Back", "--", "--", "--", "--", "--"];

    string description = "\n▸ Custom Exceptions\n\n";
    integer i;
    for (i = 0; i < USERS_PER_PAGE; ++i)
    {
        integer user_index = g_page * USERS_PER_PAGE + i;
        if (user_index < total)
        {
            buttons += [(string)(i + 1)];
            description += (string)(i + 1) + ". secondlife:///app/agent/" +
                llList2String(custom, user_index * 2) + "/about\n";
        }
        else
        {
            buttons += ["--"];
            description += (string)(i + 1) + ". --\n";
        }
    }

    if (g_page > 0) buttons = llListReplaceList(buttons, ["◀"], 1, 1);
    if (g_page + 1 < pages) buttons = llListReplaceList(buttons, ["▶"], 2, 2);

    description += "\nPage " + (string)(g_page + 1) + " / " + (string)pages;
    if (g_menu_stage == STAGE_REMOVE) description += "\nChoose someone to remove.";
    else description += "\nChoose someone to edit their exceptions.";
    llDialog(id, description, buttons, g_menu_channel);
}

open_add_menu(key id)
{
    open_listener(id);
    g_menu_stage = STAGE_ADD;

    key wearer = llGetOwner();
    vector wearer_position = get_wearer_position();

    // The lists need the room. The next MEMORY_REPORT lowers it again
    llSetMemoryLimit(65536);
    list agents = llGetAgentList(AGENT_LIST_REGION, []);
    list people_by_distance = [];
    integer i;
    integer count = llGetListLength(agents);

    for (i = 0; i < count; ++i)
    {
        key person = llList2Key(agents, i);
        if (person != wearer)
        {
            vector position = llList2Vector(llGetObjectDetails(person, [OBJECT_POS]), 0);
            people_by_distance += [llVecDist(wearer_position, position), (string)person];
        }
    }

    agents = [];
    people_by_distance = llListSort(people_by_distance, 2, TRUE);

    g_nearby_people = [];
    string description = "\n1. Custom UUID\n";
    list buttons = ["Back", "--", "--", "1"];
    count = llGetListLength(people_by_distance) / 2;

    for (i = 0; i < MAX_NEARBY; ++i)
    {
        if (i < count)
        {
            string person_id = llList2String(people_by_distance, i * 2 + 1);
            g_nearby_people += [person_id];
            buttons += [(string)(i + 2)];
            description += (string)(i + 2) + ". secondlife:///app/agent/" + person_id + "/about\n";
        }
        else
        {
            buttons += ["--"];
            description += (string)(i + 2) + ". --\n";
        }
    }

    while (llGetListLength(buttons) < 12)
    {
        buttons += ["--"];
    }

    llDialog(id, description, buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CUSTOM PEOPLE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

add_custom(key id, string person)
{
    if (person == (string)llGetOwner())
    {
        if (id == llGetOwner()) send_error(id, "You can't give yourself exceptions.");
        else send_error(id, "The wearer can't be given exceptions.");
        open_custom_menu(id);
        return;
    }

    list custom = get_custom_list();
    if (llListFindList(custom, [person]) == -1)
    {
        if (llGetListLength(custom) / 2 >= MAX_CUSTOM)
        {
            send_error(id, "The list is full (" + (string)MAX_CUSTOM + "). Remove someone first.");
            g_menu_stage = STAGE_CUSTOM;
            open_custom_menu(id);
            return;
        }

        llLinksetDataWrite("$ex_custom", llDumpList2String(custom + [person, "0"], ","));
        send_message(
            id,
            "Added secondlife:///app/agent/" + person +
                "/about to custom exceptions. Choose what they may do."
        );
    }

    // Go on to what they can do
    g_target_group = person;
    open_exceptions_menu(id);
}

remove_custom(key id, integer user_index)
{
    list custom = get_custom_list();
    if (user_index * 2 >= llGetListLength(custom)) return;
    string person = llList2String(custom, user_index * 2);
    llLinksetDataWrite(
        "$ex_custom", llDumpList2String(llDeleteSubList(custom, user_index * 2, user_index * 2 + 1), ",")
    );
    send_message(id, "Removed secondlife:///app/agent/" + person + "/about from custom exceptions.");
    apply_exceptions();
}

finish_uuid_check(integer is_person)
{
    g_is_checking = FALSE;
    llSetTimerEvent(0.0);
    key id = g_check_user;

    // The menu can be closed, or someone else's by now
    if (id != g_menu_user || g_menu_listener == 0 || !can_change_exceptions(id)) return;

    if (!is_person)
    {
        send_error(id, "That UUID isn't an avatar.");
        open_custom_menu(id);
        return;
    }

    add_custom(id, g_check_person);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

handle_main_menu(key id, string msg)
{
    if (msg == "Back")
    {
        close_menu();
        llMessageLinked(LINK_THIS, RLV_MENU, "", id);
        return;
    }

    if (msg == "Owner" || msg == "Trust")
    {
        g_target_group = "primary";
        if (msg == "Trust") g_target_group = "secondary";
        open_exceptions_menu(id);
        return;
    }

    if (msg == "Custom")
    {
        g_page = 0;
        g_menu_stage = STAGE_CUSTOM;
        open_custom_menu(id);
        return;
    }

    open_main_menu(id);
}

handle_exceptions_menu(key id, string msg)
{
    if (msg == "Back")
    {
        if (g_target_group == "primary" || g_target_group == "secondary")
        {
            open_main_menu(id);
        }
        else
        {
            g_menu_stage = STAGE_CUSTOM;
            open_custom_menu(id);
        }

        return;
    }

    integer number = (integer)llGetSubString(msg, 0, 0);
    if (number >= 1 && number <= 8)
    {
        save_bits(g_target_group, get_bits(g_target_group) ^ (1 << (number - 1)));
        apply_exceptions();
    }

    open_exceptions_menu(id);
}

handle_custom_menu(key id, string msg)
{
    if (msg == "Back")
    {
        if (g_menu_stage == STAGE_REMOVE)
        {
            g_menu_stage = STAGE_CUSTOM;
            open_custom_menu(id);
        }
        else
        {
            open_main_menu(id);
        }

        return;
    }

    if (msg == "◀")
    {
        --g_page;
    }
    else if (msg == "▶")
    {
        ++g_page;
    }
    else if (msg == "+ Add")
    {
        open_add_menu(id);
        return;
    }
    else if (msg == "- Remove")
    {
        g_menu_stage = STAGE_REMOVE;
    }
    else
    {
        integer number = (integer)msg;
        integer user_index = g_page * USERS_PER_PAGE + number - 1;
        if (number >= 1 && number <= USERS_PER_PAGE && user_index < llGetListLength(get_custom_list()) / 2)
        {
            if (g_menu_stage == STAGE_REMOVE)
            {
                remove_custom(id, user_index);
                g_menu_stage = STAGE_CUSTOM;
            }
            else
            {
                g_target_group = llList2String(get_custom_list(), user_index * 2);
                open_exceptions_menu(id);
                return;
            }
        }
    }

    open_custom_menu(id);
}

handle_add_menu(key id, string msg)
{
    if (msg == "Back")
    {
        g_menu_stage = STAGE_CUSTOM;
        open_custom_menu(id);
        return;
    }

    if (msg == "1")
    {
        // The text box answers on its own channel, so an old dialog isn't read as a UUID
        g_menu_stage = STAGE_UUID;
        llListenRemove(g_menu_listener);
        g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
        llTextBox(id, "\nEnter the UUID of the person to add:\n", g_menu_channel - 1);
        return;
    }

    integer number = (integer)msg;
    if (number >= 2 && number - 2 < llGetListLength(g_nearby_people))
    {
        add_custom(id, llList2String(g_nearby_people, number - 2));
        return;
    }

    open_add_menu(id);
}

handle_uuid_input(key id, string msg)
{
    key person = (key)llToLower(llStringTrim(msg, STRING_TRIM));
    g_menu_stage = STAGE_CUSTOM;

    if (person)
    {
        // Ask Second Life if it's a person. finish_uuid_check gets the answer
        g_is_checking = TRUE;
        g_check_person = (string)person;
        g_check_user = id;
        g_check_query = llRequestAgentData(person, DATA_BORN);
        llSetTimerEvent(CHECK_TIMEOUT);
        return;
    }

    send_error(id, "That isn't a valid UUID.");
    open_custom_menu(id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);

        if (llLinksetDataRead("$ex_primary") == "")
        {
            llLinksetDataWrite("$ex_primary", (string)DEFAULT_OWNER_BITS);
        }

        if (llLinksetDataRead("$ex_secondary") == "")
        {
            llLinksetDataWrite("$ex_secondary", (string)DEFAULT_TRUST_BITS);
        }

        apply_exceptions();
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
        {
            report_memory(str);
            return;
        }

        if (num == EXCEPTIONS_MENU) open_main_menu(id);
        else if (num == ACCESS_CHANGED) apply_exceptions();
    }

    dataserver(key query_id, string data)
    {
        if (g_is_checking && query_id == g_check_query) finish_uuid_check(data != "");
    }

    timer()
    {
        // No answer: it isn't a person
        if (g_is_checking) finish_uuid_check(FALSE);
        else llSetTimerEvent(0.0);
    }

    listen(integer channel, string name, key id, string msg)
    {
        if ((channel != g_menu_channel && channel != g_menu_channel - 1) || id != g_menu_user)
        {
            return;
        }

        // The text box and the menus answer on different channels
        if ((channel == g_menu_channel - 1) != (g_menu_stage == STAGE_UUID)) return;

        // Their access can change while the menu is open
        if (!can_change_exceptions(id))
        {
            if (id == llGetOwner()) send_denied(id, "The collar is locked tight.");
            else send_denied(id, "Only an owner can do that.");
            close_menu();
            return;
        }

        if (g_menu_stage == STAGE_MAIN) handle_main_menu(id, msg);
        else if (g_menu_stage == STAGE_EXCEPTIONS) handle_exceptions_menu(id, msg);
        else if (g_menu_stage == STAGE_CUSTOM || g_menu_stage == STAGE_REMOVE) handle_custom_menu(id, msg);
        else if (g_menu_stage == STAGE_ADD) handle_add_menu(id, msg);
        else if (g_menu_stage == STAGE_UUID) handle_uuid_input(id, msg);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDeleteFound("^\\$ex_", "");
            llLinksetDataDelete("rlv_req:except");
            llResetScript();
        }
    }
}
