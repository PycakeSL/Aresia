// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  access.lsl
//
//  The Access menu: who can use the collar.
//
//    Owner    can change everything.
//    Trust    can use the menus.
//    Block    can't use the collar at all.
//    Public   everyone counts as Trust.
//    Friends  the wearer's friends count as Trust.
//    Group    people with the HUD's group active count as Trust.
//    Trust Wearer  the wearer can add people to Trust while locked.
//    Block Wearer  the wearer can't use the collar. It ends when there is
//                  no other owner left.
//
//  Without an owner the wearer can change everything, except when someone
//  else locked the collar while Public is on, or while they are captured.
//
//  Chat: access | access list | add <owner|trust|block> [uuid]
//        rem <owner|trust|block> [uuid] | public|friends|group on|off
//
//  Saved in linkset data:
//    $auth_users         person,role,person,role,... (0 blocked, 1 trust, 2 owner)
//    $auth_public        "1" or "0", like the next three
//    $auth_friends
//    $auth_group
//    $auth_trust_wearer
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer USERS_PER_PAGE     = 6;
integer CHOICES_PER_PAGE   = 7;      // the people nearby, and Custom UUID
string  HELP_NOTECARD      = "~Access_Help";
float   CONSENT_TIMEOUT    = 120.0;  // seconds to answer a question
float   UUID_CHECK_TIMEOUT = 15.0;   // seconds to find out if a Custom UUID is an avatar

// Played when someone accepts to be the wearer's owner.
// OpenCollar's drop_808_0010 (CC BY-SA 4.0; the TR-808 sample by Michael Fischer)
key   OWNER_SOUND  = "f364b699-fb35-1640-d40b-ba59bdd5f7b7";
float OWNER_VOLUME = 1.0;  // 0.0 = no sound

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer MAIN_DIALOG_MENU           = 1000;  // opens the main menu
integer ACCESS_MENU                = 2000;  // opens this menu
integer ACCESS_AUTH_CHECK          = 2001;  // main.lsl asks what access id has
integer ACCESS_AUTH_CHECK_RESPONSE = 2002;  // "access|public|" + what was asked
integer ACCESS_CHANGED             = 2004;  // the lists or the toggles changed
integer CHAT_COMMAND               = 7000;  // a chat command, id = who said it
integer CAPTURE_LINK               = 8300;  // "" opens the Capture menu
integer CAPTURE_ACTION             = 8301;  // "trust+", "trust-", "block+" or "block-" for id
integer MEMORY_REPORT              = 9990;  // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                 = 9991;  // settings.lsl says these to id
integer SAY_LIST                   = 9992;  // a part of the access list
integer SAY_ERROR                  = 9993;
integer SAY_CHAT                   = 9995;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ROLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer ROLE_NONE    = -1;
integer ROLE_BLOCKED = 0;
integer ROLE_TRUST   = 1;
integer ROLE_OWNER   = 2;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer STAGE_MAIN           = 0;
integer STAGE_BLOCK_ADD      = 1;
integer STAGE_BLOCK_REMOVE   = 2;
integer STAGE_TRUST_ADD      = 3;
integer STAGE_TRUST_REMOVE   = 4;
integer STAGE_OWNER_ADD      = 5;
integer STAGE_OWNER_REMOVE   = 6;
integer STAGE_CUSTOM_ADD     = 7;
integer STAGE_WEARER_CONSENT = 20;  // the wearer has to answer a question first

list g_menu_buttons = [
    "Back", "List", "Help",
    "Trust Wearer", "Block Wearer", "Capture",
    "Public", "Friends", "Group",
    "Owner", "Trust", "Block"
];

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Who can use the collar
list    g_users          = [];  // [person, role, person, role, ...]
integer g_public_access  = FALSE;
integer g_friends_access = FALSE;
integer g_group_access   = FALSE;
integer g_trust_wearer   = FALSE;

// The menu
integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_textbox_listener;
integer g_menu_stage;
key     g_menu_user;
integer g_menu_page   = 0;
integer g_shown_role;    // the list that is open
list    g_shown_users = [];

// A question to the wearer, or to someone who is asked to be an owner
integer g_consent_channel;
integer g_consent_listener;  // 0 = no question open
float   g_consent_expires;
key     g_consent_asker;
key     g_consent_person;
integer g_consent_role;

// Finding out if a Custom UUID is an avatar
integer g_is_checking;
key     g_check_query;
key     g_check_person;
key     g_check_asker;
integer g_check_role;
float   g_check_expires;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// UTILITY FUNCTIONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Sends a chat message through settings.lsl. NULL_KEY says it in local chat.
send_message(key id, string msg)
{
    llMessageLinked(LINK_THIS, SAY_CHAT, msg, id);
}

// Runs the timer for whatever ends first: the question or the UUID check.
update_timer()
{
    float next_time = 0.0;
    if (g_consent_listener) next_time = g_consent_expires;

    if (g_is_checking && (next_time == 0.0 || g_check_expires < next_time))
    {
        next_time = g_check_expires;
    }

    if (next_time == 0.0)
    {
        llSetTimerEvent(0.0);
        return;
    }

    float wait_time = next_time - llGetTime();
    if (wait_time < 0.1) wait_time = 0.1;
    llSetTimerEvent(wait_time);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer get_access(key id)
{
    integer index = llListFindList(g_users, [(string)id]);
    integer role = ROLE_NONE;
    if (index != -1) role = (integer)llList2String(g_users, index + 1);

    if (id == llGetOwner())
    {
        // Nobody else owns them, so the wearer can change everything
        if (role != ROLE_OWNER && !has_other_owner(NULL_KEY) && llLinksetDataRead("$captured") == "")
        {
            if (g_public_access &&
                llLinksetDataRead("$lock_status") == "1" &&
                llLinksetDataRead("$rank:lock") != "")
            {
                return ROLE_NONE;
            }

            return ROLE_OWNER;
        }

        return role;
    }

    if (index != -1) return role;

    // Public, Friends and Group count as Trust
    if (g_public_access || (g_friends_access && llIsFriend(id)) || (g_group_access && llSameGroup(id)))
    {
        return ROLE_TRUST;
    }

    return ROLE_NONE;
}

integer has_other_owner(key except_id)
{
    integer i;
    for (i = 0; i < llGetListLength(g_users); i += 2)
    {
        key person = (key)llList2String(g_users, i);
        integer role = llList2Integer(g_users, i + 1);

        if (role == ROLE_OWNER && person != except_id) return TRUE;
    }

    return FALSE;
}

// Owners, and the wearer unless they are blocked.
integer can_use_menu(key id)
{
    integer access = get_access(id);
    return (access == ROLE_OWNER || (id == llGetOwner() && access != ROLE_BLOCKED));
}

// The wearer can't touch the Owner list. While locked they can only add to Block, and to Trust with
// Trust Wearer on.
integer can_edit_list(key id, integer role, integer is_adding)
{
    if (get_access(id) == ROLE_OWNER) return TRUE;
    string reason = "Only an owner can do that.";
    if (id == llGetOwner() && role != ROLE_OWNER)
    {
        reason = "";

        if (llLinksetDataRead("$lock_status") == "1")
        {
            if (!is_adding)
            {
                reason = "The collar is locked tight.";
            }
            else if (role == ROLE_TRUST && !g_trust_wearer)
            {
                reason = "While locked, adding to trust needs Trust Wearer on.";
            }
        }
    }

    if (reason == "") return TRUE;
    llMessageLinked(LINK_THIS, SAY_DENIED, reason, id);

    return FALSE;
}

// Adding someone also takes them off the list they're on, so both have to be allowed.
integer can_put_on_list(key id, key person, integer role)
{
    // A helpless captive can't move their captor
    if (id == llGetOwner() && llSubStringIndex(llLinksetDataRead("$captured"), (string)person + "|1") == 0)
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "You're helpless, so your captor stays.", id);
        return FALSE;
    }

    integer index = llListFindList(g_users, [(string)person]);
    if (index != -1)
    {
        integer old_role = (integer)llList2String(g_users, index + 1);
        if (old_role != role && !can_edit_list(id, old_role, FALSE)) return FALSE;
    }

    return can_edit_list(id, role, TRUE);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCESS LIST
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The people on one list. Block leaves out the wearer: that's Block Wearer.
list get_users(integer role)
{
    list users = [];
    integer i;
    for (i = 0; i < llGetListLength(g_users); i += 2)
    {
        if ((llList2Integer(g_users, i + 1) == role) &&
            ((role != ROLE_BLOCKED) || (llList2String(g_users, i) != (string)llGetOwner())))
        {
            users += llList2String(g_users, i);
        }
    }

    return users;
}

save_users()
{
    // Block Wearer ends when there is no other owner and no captor
    integer index = llListFindList(g_users, [(string)llGetOwner(), "0"]);
    if ((index != -1) && (!has_other_owner(llGetOwner())) && (llLinksetDataRead("$captured") == ""))
    {
        g_users = llDeleteSubList(g_users, index, index + 1);
    }

    llLinksetDataWrite("$auth_users", llDumpList2String(g_users, ","));
    llLinksetDataWrite("$auth_group", (string)g_group_access);
    llLinksetDataWrite("$auth_public", (string)g_public_access);
    llLinksetDataWrite("$auth_friends", (string)g_friends_access);
    llLinksetDataWrite("$auth_trust_wearer", (string)g_trust_wearer);
    llMessageLinked(LINK_THIS, ACCESS_CHANGED, "", NULL_KEY);
}

// Adds someone or moves them to another list. FALSE when nothing changed, or when someone is asked
// first.
integer add_user(key id, integer role)
{
    key wearer = llGetOwner();
    integer index = llListFindList(g_users, [(string)id]);

    list role_names = ["blocked", "trust", "owner"];
    string new_role_name = llList2String(role_names, role);

    key changer = g_menu_user;

    integer old_role = ROLE_NONE;

    if (index != -1) old_role = (integer)llList2String(g_users, index + 1);

    // They're already on this list
    if (old_role == role)
    {
        string who_is = "secondlife:///app/agent/" + (string)id + "/about is";
        if (id == changer) who_is = "You're";
        llMessageLinked(
            LINK_THIS, SAY_ERROR, who_is + " already on the " + new_role_name + " list.", changer
        );
        return FALSE;
    }

    // The new owner has to accept first
    if (role == ROLE_OWNER && id != wearer && changer == wearer)
    {
        if (llGetAgentSize(id) == ZERO_VECTOR)
        {
            llMessageLinked(
                LINK_THIS,
                SAY_ERROR,
                "secondlife:///app/agent/" + (string)id + "/about needs to be in this region to be asked.",
                changer
            );
        }
        else
        {
            ask_consent(
                changer,
                id,
                ROLE_OWNER,
                "\nsecondlife:///app/agent/" + (string)wearer +
                    "/about wants you as their owner on their " + llLinksetDataRead("$item_name") +
                    ".\n\nDo you accept?\n"
            );
        }

        return FALSE;
    }

    // The wearer would lose their ownership: make sure they want that
    if (id == wearer &&
        changer == wearer &&
        old_role == ROLE_OWNER &&
        role == ROLE_TRUST &&
        has_other_owner(wearer))
    {
        ask_consent(
            changer,
            id,
            ROLE_TRUST,
            "\nYou're about to move yourself from owner to trust. Only another owner can make you an owner again. Are you sure?\n"
        );
        return FALSE;
    }

    // Blocking the wearer is done with Block Wearer
    if (id == wearer && role == ROLE_BLOCKED)
    {
        if (changer == wearer) llMessageLinked(LINK_THIS, SAY_ERROR, "You can't block yourself.", changer);
        else llMessageLinked(LINK_THIS, SAY_ERROR, "Use Block Wearer to block the wearer.", changer);
        return FALSE;
    }

    // Add or move them
    if (index != -1)
    {
        string old_role_name = llList2String(role_names, old_role);

        g_users = llListReplaceList(g_users, [(string)role], index + 1, index + 1);

        if (id == wearer)
        {
            send_message(wearer, "You're now " + new_role_name + " on your own collar.");
        }
        else
        {
            send_message(
                wearer,
                "secondlife:///app/agent/" + (string)id + "/about" + " moved from " + old_role_name +
                    " to " + new_role_name + "."
            );
            send_message(
                id,
                "You're now " + new_role_name + " on secondlife:///app/agent/" + (string)wearer +
                    "/about's collar."
            );
        }
    }
    else
    {
        g_users += (string)id;
        g_users += (string)role;

        if (id == wearer)
        {
            send_message(wearer, "You've been added as " + new_role_name + " on your own collar.");
        }
        else
        {
            send_message(
                wearer,
                "secondlife:///app/agent/" + (string)id + "/about" + " was added to your " +
                    new_role_name + " list."
            );
            send_message(
                id,
                "You've been added as " + new_role_name + " on secondlife:///app/agent/" + (string)wearer +
                    "/about's collar."
            );
        }
    }

    save_users();

    return TRUE;
}

remove_user(key id, key person, integer role)
{
    if (!can_edit_list(id, role, FALSE)) return;

    // A helpless captive can't remove their captor
    if (id == llGetOwner() && llSubStringIndex(llLinksetDataRead("$captured"), (string)person + "|1") == 0)
    {
        llMessageLinked(LINK_THIS, SAY_DENIED, "You're helpless, so your captor stays.", id);
        return;
    }

    string list_name = llList2String(["block", "trust", "owner"], role);
    integer index = llListFindList(g_users, [(string)person]);
    if (index == -1 || llList2Integer(g_users, index + 1) != role)
    {
        string who_is = "secondlife:///app/agent/" + (string)person + "/about isn't";
        if (person == id) who_is = "You aren't";
        llMessageLinked(LINK_THIS, SAY_ERROR, who_is + " on the " + list_name + " list.", id);
        return;
    }

    // The wearer would lose their ownership: make sure they want that
    if (role == ROLE_OWNER && person == llGetOwner() && id == llGetOwner() && has_other_owner(llGetOwner()))
    {
        ask_consent(
            id,
            person,
            ROLE_NONE,
            "\nYou're about to remove yourself as an owner. Only another owner can add you back. Are you sure?\n"
        );
        return;
    }

    g_users = llDeleteSubList(g_users, index, index + 1);
    save_users();

    if (person == id)
    {
        send_message(id, "You're no longer on the " + list_name + " list.");
    }
    else
    {
        send_message(
            id,
            "secondlife:///app/agent/" + (string)person + "/about was removed from the " + list_name +
                " list."
        );
    }
}

// Says all the lists in chat, in parts, because a message can only be so long.
send_user_list(key id)
{
    list lines = ["➤ Access Lists", "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"];
    integer role;
    for (role = ROLE_OWNER; role >= ROLE_BLOCKED; --role)
    {
        list users = get_users(role);
        lines += [llList2String(["└─── Blocked", "├─── Trust", "├─── Owner"], role)];
        string indent = "│   ";
        if (role == ROLE_BLOCKED) indent = "    ";
        integer count = llGetListLength(users);
        integer user_index;
        for (user_index = 0; user_index < count; ++user_index)
        {
            string branch = "├── ";
            if (user_index == count - 1) branch = "└── ";
            lines += [indent + branch + "secondlife:///app/agent/" + llList2String(users, user_index) +
                "/about"];
        }
    }

    lines += ["━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"];

    string part = "";
    integer part_length = 0;
    integer link_count = 0;
    integer total = llGetListLength(lines);
    integer i;

    for (i = 0; i < total; ++i)
    {
        string line = llList2String(lines, i);

        // Its size in bytes
        string encoded = llStringToBase64(line);
        integer line_length = llStringLength(encoded) / 4 * 3 -
            (llGetSubString(encoded, -1, -1) == "=") -
            (llGetSubString(encoded, -2, -2) == "=") + 1;

        integer is_link = (llSubStringIndex(line, "secondlife:///app/agent/") != -1);

        // This part is full: send it and start a new one
        if ((part_length + line_length > 900) || (is_link && link_count >= 10))
        {
            llMessageLinked(LINK_THIS, SAY_LIST, part, id);

            part = " ";
            part_length = 0;
            link_count = 0;
        }

        part += "\n" + line;
        part_length += line_length;

        if (is_link) link_count++;
    }

    if (part != "") llMessageLinked(LINK_THIS, SAY_LIST, part, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CONSENT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Asks the wearer, or for the Owner role the person who would become an owner. One question at a time.
ask_consent(key asker, key person, integer role, string description)
{
    if (g_consent_listener)
    {
        llMessageLinked(
            LINK_THIS, SAY_ERROR, "Someone is already being asked. Try again in a moment.", asker
        );
        return;
    }

    key asked_person = llGetOwner();
    if (role == ROLE_OWNER) asked_person = person;
    g_consent_asker = asker;
    g_consent_person = person;
    g_consent_role = role;
    g_consent_listener = llListen(g_consent_channel, "", asked_person, "");
    g_consent_expires = llGetTime() + CONSENT_TIMEOUT;
    update_timer();

    if (role == ROLE_OWNER)
    {
        send_message(asker, "Asking secondlife:///app/agent/" + (string)person + "/about…");
    }
    else if (asker == llGetOwner())
    {
        g_menu_stage = STAGE_WEARER_CONSENT;
    }
    else
    {
        send_message(asker, "Asking the wearer…");
    }

    llDialog(asked_person, description, ["Yes", "No", "Close"], g_consent_channel);
}

// answer is "" when nobody answered in time.
handle_consent(string answer)
{
    llListenRemove(g_consent_listener);
    g_consent_listener = 0;
    update_timer();

    if (g_consent_role == ROLE_OWNER)
    {
        // The answer of someone asked to be an owner
        string name_link = "secondlife:///app/agent/" + (string)g_consent_person + "/about";
        if (answer == "")
        {
            send_message(g_consent_asker, name_link + " didn't answer. Nothing changed.");
        }
        else if (answer != "Yes")
        {
            send_message(g_consent_asker, name_link + " declined to be your owner.");
        }
        else if (can_put_on_list(g_consent_asker, g_consent_person, ROLE_OWNER))
        {
            integer index = llListFindList(g_users, [(string)g_consent_person]);
            if (index != -1) g_users = llListReplaceList(g_users, [(string)ROLE_OWNER], index + 1, index + 1);
            else g_users += [(string)g_consent_person, (string)ROLE_OWNER];
            save_users();
            send_message(g_consent_asker, name_link + " accepted. They're your owner now.");
            send_message(
                g_consent_person,
                "You are now an owner on secondlife:///app/agent/" + (string)llGetOwner() + "/about's collar."
            );
            llPlaySound(OWNER_SOUND, OWNER_VOLUME);
        }

        return;
    }

    // The wearer leaves the Owner list, or moves to Trust
    if (answer == "Yes")
    {
        integer index = llListFindList(g_users, [(string)g_consent_person]);
        if (index != -1)
        {
            if (g_consent_role == ROLE_NONE) g_users = llDeleteSubList(g_users, index, index + 1);
            else g_users = llListReplaceList(g_users, [(string)g_consent_role], index + 1, index + 1);
            save_users();
        }

        send_message(g_consent_person, "Your access to your own collar has changed.");
    }

    // Their menu was waiting for this
    if (g_menu_stage == STAGE_WEARER_CONSENT)
    {
        g_menu_stage = STAGE_MAIN;

        if (answer != "" && can_use_menu(g_menu_user))
        {
            llDialog(g_menu_user, get_main_description(), g_menu_buttons, g_menu_channel);
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CUSTOM UUID
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Second Life is asked if it's an avatar. finish_uuid_check goes on with the answer.
check_uuid(key id, string uuid_text, integer role)
{
    key person = (key)llToLower(llStringTrim(uuid_text, STRING_TRIM));
    g_menu_stage = STAGE_MAIN;

    if (person)
    {
        g_is_checking = TRUE;
        g_check_person = person;
        g_check_asker = id;
        g_check_role = role;
        g_check_query = llRequestAgentData(person, DATA_BORN);
        g_check_expires = llGetTime() + UUID_CHECK_TIMEOUT;
        update_timer();
        return;
    }

    llMessageLinked(LINK_THIS, SAY_ERROR, "That isn't a valid UUID.", id);
    llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
}

finish_uuid_check(integer is_avatar)
{
    g_is_checking = FALSE;
    update_timer();
    key id = g_check_asker;
    if (id != g_menu_user) return;

    if (!is_avatar)
    {
        llMessageLinked(LINK_THIS, SAY_ERROR, "That UUID isn't an avatar.", id);
    }
    else if (can_put_on_list(id, g_check_person, g_check_role))
    {
        add_user(g_check_person, g_check_role);
        if (g_menu_stage == STAGE_WEARER_CONSENT) return;
    }

    if (g_menu_stage == STAGE_MAIN && can_use_menu(id))
    {
        g_menu_stage = 2 * g_check_role + 2;
        open_user_page(g_check_role, id);
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string get_main_description()
{
    string description = "\n" +
        "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Access\n\n" +
        "▸ Stored Users\n" +
        "  ↳ Owners → " + (string)llGetListLength(get_users(ROLE_OWNER)) + "\n" +
        "  ↳ Trust → " + (string)llGetListLength(get_users(ROLE_TRUST)) + "\n" +
        "  ↳ Blocked → " + (string)llGetListLength(get_users(ROLE_BLOCKED)) + "\n\n" +
        "▸ Toggles\n" +
        "  ↳ Public → " + llGetSubString("✕✔", g_public_access, g_public_access) + "\n" +
        "  ↳ Friends → " + llGetSubString("✕✔", g_friends_access, g_friends_access) + "\n" +
        "  ↳ Group → " + llGetSubString("✕✔", g_group_access, g_group_access) + "\n" +
        "  ↳ Trust Wearer → " + llGetSubString("✕✔", g_trust_wearer, g_trust_wearer) + "\n" +
        "  ↳ Block Wearer → " +
        llList2String(["✕", "✔"], llListFindList(g_users, [(string)llGetOwner(), "0"]) != -1) + "\n\n" +
        "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n" +
        "Add or manage who can use the collar.";

    return description;
}

// Opens a list to add people to, or to remove them from. FALSE when that isn't allowed.
integer open_list(key id, integer role, integer is_adding)
{
    if (!can_edit_list(id, role, is_adding)) return FALSE;
    g_menu_stage = 2 * role + 2 - is_adding;
    if (is_adding) open_add_page(role, id);
    else open_user_page(role, id);

    return TRUE;
}

// The people on a list. A number removes someone.
open_user_page(integer role, key id)
{
    g_shown_users = get_users(role);
    integer total = llGetListLength(g_shown_users);
    integer first = g_menu_page * USERS_PER_PAGE;

    // That page is gone
    if (first >= total)
    {
        g_menu_page = 0;
        first = 0;
    }

    list buttons = ["Back", "--", "--", "--", "Add", "--"];
    string description = "\n▸ Access → " + llList2String(["Block", "Trust", "Owner"], role) + "\n\n";
    integer i;

    for (i = 0; i < USERS_PER_PAGE; ++i)
    {
        string number = (string)(i + 1);
        if (first + i < total)
        {
            buttons += number;
            description += number + ". secondlife:///app/agent/" +
                llList2String(g_shown_users, first + i) + "/about\n";
        }
        else
        {
            buttons += "--";
            description += number + ". --\n";
        }
    }

    if (g_menu_page > 0) buttons = llListReplaceList(buttons, ["◀"], 1, 1);
    if (first + USERS_PER_PAGE < total) buttons = llListReplaceList(buttons, ["▶"], 2, 2);

    description += "\nPage " + (string)(g_menu_page + 1) + " / " +
        (string)((total + USERS_PER_PAGE - 1) / USERS_PER_PAGE + (total == 0)) +
        "\n\nChoose a number to remove them.";

    g_shown_role = role;
    llDialog(id, description, buttons, g_menu_channel);
}

// The people in the region, the nearest first.
open_add_page(integer role, key id)
{
    key wearer = llGetOwner();
    vector wearer_position = llList2Vector(llGetObjectDetails(wearer, [OBJECT_POS]), 0);

    // The lists below need the room. main.lsl lowers the limit again later
    llSetMemoryLimit(65536);
    list people = llGetAgentList(AGENT_LIST_REGION, []);
    list by_distance = [];
    integer i;

    for (i = 0; i < llGetListLength(people); ++i)
    {
        key person = llList2Key(people, i);
        by_distance += [
            llVecDist(wearer_position, llList2Vector(llGetObjectDetails(person, [OBJECT_POS]), 0)), person
        ];
    }

    g_shown_users = llList2ListStrided(llDeleteSubList(llListSort(by_distance, 2, TRUE), 0, 0), 0, -1, 2);

    // The wearer comes first. Block doesn't show them: that's Block Wearer
    integer wearer_index = llListFindList(g_shown_users, [wearer]);
    if (wearer_index != -1)
    {
        g_shown_users = llDeleteSubList(g_shown_users, wearer_index, wearer_index);
    }

    if (role != ROLE_BLOCKED) g_shown_users = [wearer] + g_shown_users;

    list buttons = ["Back", "--", "--", "1"];
    string description = "\n1. Custom UUID\n";

    integer max_people = CHOICES_PER_PAGE - 1;

    for (wearer_index = 0; wearer_index < max_people; ++wearer_index)
    {
        if (wearer_index < llGetListLength(g_shown_users))
        {
            key person = llList2Key(g_shown_users, wearer_index);

            buttons += (string)(wearer_index + 2);

            description += (string)(wearer_index + 2) + ". secondlife:///app/agent/" + (string)person +
                "/about\n";
        }
        else
        {
            buttons += "--";
            description += (string)(wearer_index + 2) + ". --\n";
        }
    }

    while (llGetListLength(buttons) < 12)
    {
        buttons += "--";
    }

    g_shown_role = role;
    llDialog(id, description, buttons, g_menu_channel);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            // A new wearer starts with an empty list
            llLinksetDataDelete("$auth_users");
            llLinksetDataDelete("$auth_public");
            llLinksetDataDelete("$auth_friends");
            llLinksetDataDelete("$auth_trust_wearer");
            llLinksetDataDelete("$auth_group");
            llResetScript();
        }
    }

    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        g_consent_channel = -1 - (integer)llFrand(2000000000.0);

        // The lists survive a reset
        g_users = llParseString2List(llLinksetDataRead("$auth_users"), [","], []);
        g_public_access = (llLinksetDataRead("$auth_public") == "1");
        g_friends_access = (llLinksetDataRead("$auth_friends") == "1");
        g_trust_wearer = (llLinksetDataRead("$auth_trust_wearer") == "1");
        g_group_access = (llLinksetDataRead("$auth_group") == "1");
        save_users();
    }

    timer()
    {
        float now = llGetTime();
        if (g_consent_listener && now >= g_consent_expires) handle_consent("");
        if (g_is_checking && now >= g_check_expires) finish_uuid_check(FALSE);
        update_timer();
    }

    dataserver(key query_id, string data)
    {
        // Only avatars get an answer
        if (g_is_checking && query_id == g_check_query) finish_uuid_check(data != "");
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_consent_channel)
        {
            if (g_consent_listener) handle_consent(msg);
            return;
        }

        if (channel == g_menu_channel - 1)
        {
            // The Custom UUID text box
            llListenRemove(g_textbox_listener);
            g_textbox_listener = 0;
            if (g_menu_stage == STAGE_CUSTOM_ADD) check_uuid(id, msg, g_shown_role);
            return;
        }

        // An old dialog, while the text box is open
        if (channel != g_menu_channel || g_menu_stage == STAGE_CUSTOM_ADD) return;

        if (g_menu_stage == STAGE_MAIN)
        {
            // The Access menu
            integer access = get_access(id);

            if (msg == "List")
            {
                send_user_list(id);
                llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
                return;
            }

            if (msg == "Back")
            {
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, MAIN_DIALOG_MENU, "", id);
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
                        LINK_THIS,
                        SAY_ERROR,
                        "The " + HELP_NOTECARD + " notecard is missing from the HUD.",
                        id
                    );
                }

                llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
                return;
            }

            if (msg == "--")
            {
                llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
                return;
            }

            if (!can_use_menu(id))
            {
                llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
                return;
            }

            integer has_changed = FALSE;

            // Open one of the lists
            integer role = llListFindList(["Block", "Trust", "Owner"], [msg]);
            if (role != -1)
            {
                g_menu_page = 0;
                g_menu_stage = 2 * role + 2;
                open_user_page(role, id);
                return;
            }

            if (msg == "Capture")
            {
                llListenRemove(g_menu_listener);
                llMessageLinked(LINK_THIS, CAPTURE_LINK, "", id);
                return;
            }

            // Block Wearer puts the wearer on the Block list
            if (msg == "Block Wearer")
            {
                key wearer = llGetOwner();
                integer index = llListFindList(g_users, [(string)wearer]);

                if (access != ROLE_OWNER || id == wearer)
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "Only another owner can do that.", id);
                }
                else if (index != -1 && llList2String(g_users, index + 1) != "0")
                {
                    llMessageLinked(
                        LINK_THIS,
                        SAY_ERROR,
                        "The wearer is on the trust or owner list. Remove them from it first.",
                        id
                    );
                }
                else
                {
                    if (index == -1) g_users += [(string)wearer, "0"];
                    else g_users = llDeleteSubList(g_users, index, index + 1);
                    send_message(wearer, "Block Wearer → " + llList2String(["✕", "✔"], index == -1));
                    has_changed = TRUE;
                }
            }
            else if (msg == "Trust Wearer")
            {
                if (access == ROLE_OWNER)
                {
                    g_trust_wearer = !g_trust_wearer;
                    has_changed = TRUE;
                }
                else
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "Only an owner can do that.", id);
                }
            }
            else if (msg == "Public" || msg == "Friends" || msg == "Group")
            {
                // These follow the lock, because they let more people in
                if (id == llGetOwner() && llLinksetDataRead("$lock_status") == "1" && access != ROLE_OWNER)
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "The collar is locked tight.", id);
                }
                else
                {
                    if (msg == "Public") g_public_access = !g_public_access;
                    else if (msg == "Friends") g_friends_access = !g_friends_access;
                    else g_group_access = !g_group_access;
                    has_changed = TRUE;
                }
            }

            if (has_changed) save_users();

            llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
        }
        else if (g_menu_stage == STAGE_BLOCK_REMOVE ||
            g_menu_stage == STAGE_TRUST_REMOVE ||
            g_menu_stage == STAGE_OWNER_REMOVE)
        {
            // The people on a list
            if (msg == "Back")
            {
                g_menu_stage = STAGE_MAIN;
                llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
                return;
            }

            if (msg == "Add")
            {
                if (!open_list(id, g_shown_role, TRUE)) open_user_page(g_shown_role, id);
                return;
            }

            if (msg == "◀")
            {
                g_menu_page--;
                open_user_page(g_shown_role, id);
                return;
            }

            if (msg == "▶")
            {
                g_menu_page++;
                open_user_page(g_shown_role, id);
                return;
            }

            if (msg == " " || msg == "--")
            {
                open_user_page(g_shown_role, id);
                return;
            }

            integer button_index = ((integer)msg) - 1;
            integer user_index = g_menu_page * USERS_PER_PAGE + button_index;

            // That person isn't on this page any more
            if (button_index < 0 ||
                button_index >= USERS_PER_PAGE ||
                user_index >= llGetListLength(g_shown_users))
            {
                open_user_page(g_shown_role, id);
                return;
            }

            remove_user(id, llList2Key(g_shown_users, user_index), g_shown_role);

            if (g_menu_stage == STAGE_WEARER_CONSENT) return;

            // They just removed themselves
            if (!can_use_menu(id))
            {
                llListenRemove(g_menu_listener);
                return;
            }

            open_user_page(g_shown_role, id);
        }
        else if (g_menu_stage == STAGE_BLOCK_ADD ||
            g_menu_stage == STAGE_TRUST_ADD ||
            g_menu_stage == STAGE_OWNER_ADD)
        {
            if (msg != " " && msg != "--" && msg != "Back")
            {
                // Custom UUID
                if (msg == "1")
                {
                    g_menu_stage = STAGE_CUSTOM_ADD;
                    string description = "\nEnter the UUID of the person to add:\n";

                    llListenRemove(g_textbox_listener);
                    g_textbox_listener = llListen(g_menu_channel - 1, "", id, "");
                    llTextBox(id, description, g_menu_channel - 1);
                    return;
                }
                else
                {
                    integer choice = ((integer)msg) - 2;
                    if (choice < 0 ||
                        choice >= llGetListLength(g_shown_users) ||
                        choice >= CHOICES_PER_PAGE - 1)
                    {
                        open_add_page(g_shown_role, id);
                        return;
                    }

                    string person = llList2String(g_shown_users, choice);
                    if (can_put_on_list(id, person, g_shown_role))
                    {
                        add_user(person, g_shown_role);
                        if (g_menu_stage == STAGE_WEARER_CONSENT) return;
                    }
                }
            }
            else if (msg != "Back")
            {
                open_add_page(g_shown_role, id);
                return;
            }

            // Back to the list
            g_menu_stage = 2 * g_shown_role + 2;
            open_user_page(g_shown_role, id);
        }
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == MEMORY_REPORT)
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

            return;
        }

        if (num == ACCESS_MENU || num == CHAT_COMMAND)
        {
            // A chat command opens the menu and does what its buttons do
            list words = llParseString2List(llToLower(str), [" "], []);
            string command = llList2String(words, 0);
            string value = llList2String(words, 1);
            integer role = llListFindList(["block", "trust", "owner"], [value]);
            integer toggle = llListFindList(["public", "friends", "group"], [command]);

            if (num == CHAT_COMMAND)
            {
                if (command == "access")
                {
                    if (value != "" && value != "list") return;
                }
                else if (toggle != -1)
                {
                    if (value != "on" && value != "off") return;
                }
                else if ((command != "add" && command != "rem") || role == -1)
                {
                    return;
                }

                // The same people as for the Access button
                if (!can_use_menu(id))
                {
                    llMessageLinked(LINK_THIS, SAY_DENIED, "You don't have access to this collar.", id);
                    return;
                }

                if (toggle != -1)
                {
                    // These work without opening the menu
                    if (id == llGetOwner() &&
                        llLinksetDataRead("$lock_status") == "1" &&
                        get_access(id) != ROLE_OWNER)
                    {
                        llMessageLinked(LINK_THIS, SAY_DENIED, "The collar is locked tight.", id);
                        return;
                    }

                    if (toggle == 2) g_group_access = (value == "on");
                    else if (toggle) g_friends_access = (value == "on");
                    else g_public_access = (value == "on");
                    save_users();
                    send_message(id, llList2String(["Public", "Friends", "Group"], toggle) + " → " + value);
                    return;
                }
            }

            g_menu_user = id;
            g_menu_stage = STAGE_MAIN;

            llListenRemove(g_menu_listener);
            g_menu_listener = llListen(g_menu_channel, "", id, "");

            if (value == "list")
            {
                send_user_list(id);
            }
            else if (command == "add" || command == "rem")
            {
                string person_text = llList2String(words, 2);
                if (person_text == "")
                {
                    if (open_list(id, role, command == "add")) return;
                }
                else if (command == "add")
                {
                    if (can_edit_list(id, role, TRUE))
                    {
                        check_uuid(id, person_text, role);
                        return;
                    }
                }
                else
                {
                    remove_user(id, (key)person_text, role);
                    if (g_menu_stage == STAGE_WEARER_CONSENT) return;
                }
            }

            llDialog(id, get_main_description(), g_menu_buttons, g_menu_channel);
        }

        if (num == CAPTURE_ACTION)
        {
            // The captor joins Trust, or the wearer Block, while the capture lasts
            integer index = llListFindList(g_users, [(string)id]);
            string role_text = (string)(llGetSubString(str, 0, 4) == "trust");

            if ((str == "trust+" || str == "block+") && index == -1)
            {
                g_users += [(string)id, role_text];
            }
            else if ((str == "trust-" || str == "block-") &&
                index != -1 &&
                llList2String(g_users, index + 1) == role_text)
            {
                g_users = llDeleteSubList(g_users, index, index + 1);
            }
            else
            {
                return;
            }

            save_users();
            return;
        }

        if (num == ACCESS_AUTH_CHECK)
        {
            integer access = get_access(id);

            string response = (string)access + "|" + (string)g_public_access + "|" + str;

            llMessageLinked(LINK_THIS, ACCESS_AUTH_CHECK_RESPONSE, response, id);
        }
    }
}
