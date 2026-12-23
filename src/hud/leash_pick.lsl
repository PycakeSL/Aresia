// Aresia Script
// Copyright (c) 2026 Nyach
// Licensed under the GPLv3. See LICENSE for full details:
// https://github.com/PycakeSL/Aresia

// ========================================================================
//  Collar System  -  leash_pick.lsl
//
//  The lists of the Leash menu. leash.lsl opens them, and is told here who
//  or what gets the leash.
//
//    Pass    people nearby. They have to accept, unless you pick yourself.
//    Follow  people nearby. They have to let the wearer follow them.
//    Anchor  objects nearby, or Custom to paste an object's UUID. If
//            someone else is wearing it, they have to accept.
//    Face    people and objects nearby: the wearer turns to them (RLV).
//
//  Every choice is checked again, because the leash can change hands while
//  a list is open.
//
//  Chat: anchor <uuid> | pass <uuid>
// ========================================================================

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

float   PASS_RANGE      = 20.0;  // metres
float   ANCHOR_RANGE    = 10.0;
float   FACE_RANGE      = 20.0;
integer MAX_NAME_LENGTH = 12;    // longer names are cut, or the dialog gets too long
float   CONSENT_TIMEOUT = 60.0;  // seconds to accept
integer MAX_CHOICES     = 9;     // on the buttons 1 to 9

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LINK MESSAGES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer CHAT_COMMAND                = 7000;      // a chat command, id = who said it
integer MEMORY_REPORT               = 9990;      // bytes to keep free, or "" to say the memory use
integer SAY_DENIED                  = 9991;      // settings.lsl says these to id
integer SAY_ERROR                   = 9993;
integer SAY_CHAT                    = 9995;
integer LEASH_CONFIG_REQUEST_UPDATE = 251422;    // leash.lsl sends LEASH_STATE again
integer LEASH_MENU                  = 23274274;  // opens the Leash menu, "guest" for a guest
integer LEASH_STATE                 = 23274275;  // "target|mode|length", or "" when not leashed
integer LEASH_PICK_MENU             = 23274276;  // opens a list: "pass|guest", id = who for
integer LEASH_SET                   = 23274277;  // leash.lsl leashes to: "target|mode|rank|is a follow", id = who asked

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer LEASH_MODE_AVATAR = 0;  // held by a person
integer LEASH_MODE_OBJECT = 1;  // tied to an object

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string DIVIDER = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";

integer STAGE_ANCHOR        = 3;
integer STAGE_ANCHOR_CUSTOM = 4;
integer STAGE_PASS          = 5;
integer STAGE_FACE          = 6;
integer STAGE_FOLLOW        = 7;

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// GLOBAL VARIABLES
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// The leash, from LEASH_STATE
key     g_leash_target = NULL_KEY;  // NULL_KEY = not leashed
integer g_leash_mode;

// The list that is open
integer g_menu_channel;  // the text box answers on the channel below it
integer g_menu_listener;
integer g_menu_stage;
key     g_menu_user;
integer g_guest;         // 1 = the holder, who has no access. -1 = a chat command: open no menu after it

// Someone was asked to accept
integer g_consent_channel;
integer g_consent_listener;
key     g_consent_person;
key     g_consent_asker;
integer g_consent_guest;              // the asker's g_guest
key     g_consent_target = NULL_KEY;  // who or what gets the leash
integer g_consent_mode;
integer g_consent_rank;               // the asker's rank
integer g_consent_is_follow;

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

integer count_bytes(string text)
{
    string encoded = llStringToBase64(text);
    integer padding = (llGetSubString(encoded, -1, -1) == "=") + (llGetSubString(encoded, -2, -2) == "=");

    return llStringLength(encoded) / 4 * 3 - padding;
}

// Cuts the text to what fits in a dialog.
string fit_dialog_text(string text)
{
    while (count_bytes(text) > 508)
    {
        text = llDeleteSubString(text, -2, -1);
    }

    return text;
}

integer is_valid_key(key id)
{
    if (id) return TRUE;
    return FALSE;
}

string get_name_link(key id)
{
    return "secondlife:///app/agent/" + (string)id + "/about";
}

// TRUE when RLV is on in the menu and the viewer has it.
integer is_rlv_active()
{
    if (llLinksetDataRead("$rlv_enabled") == "0") return FALSE;
    return (llLinksetDataRead("$rlv_detected") == "1");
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

// 2 = owner, 1 = trust, 0 = the wearer, -1 = anyone else.
integer get_rank(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return 2;
    if (llSubStringIndex(users, "," + (string)id + ",1,") != -1) return 1;
    if (id == llGetOwner()) return 0;

    return -1;
}

// TRUE when set_rank is above user_rank and someone of that rank (or higher) is still listed.
integer outranks(integer set_rank, integer user_rank)
{
    if (user_rank >= set_rank) return FALSE;
    if (set_rank <= 0) return TRUE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";

    return (llSubStringIndex(users, ",2,") != -1 || (set_rank == 1 && llSubStringIndex(users, ",1,") != -1));
}

// TRUE when id is the wearer and the collar is locked by someone else.
integer is_locked_wearer(key id)
{
    if (id != llGetOwner() || llLinksetDataRead("$lock_status") != "1") return FALSE;
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    if (llSubStringIndex(users, "," + (string)id + ",2,") != -1) return FALSE;

    return (llSubStringIndex(users, ",2,") != -1 ||
        (llLinksetDataRead("$auth_public") == "1" && llLinksetDataRead("$rank:lock") != "") ||
        llLinksetDataRead("$captured") != "");
}

integer has_access(key id)
{
    string users = "," + llLinksetDataRead("$auth_users") + ",";
    string id_entry = "," + (string)id + ",";
    if (llSubStringIndex(users, id_entry + "2,") != -1 || llSubStringIndex(users, id_entry + "1,") != -1)
    {
        return TRUE;
    }

    if (llSubStringIndex(users, id_entry + "0,") != -1)
    {
        return (id == llGetOwner() &&
            llSubStringIndex(users, ",2,") == -1 &&
            llLinksetDataRead("$captured") == "");
    }

    if (id == llGetOwner()) return TRUE;

    return (llLinksetDataRead("$auth_public") == "1" ||
        (llLinksetDataRead("$auth_friends") == "1" && llIsFriend(id)) ||
        (llLinksetDataRead("$auth_group") == "1" && llSameGroup(id)));
}

// Pass, Follow and Anchor. Says why not when it's refused.
integer can_change_leash(key id)
{
    string reason = "";
    if (is_locked_wearer(id))
    {
        if (!is_own_leash()) reason = "The collar is locked tight.";
    }
    else if (is_outranked(id))
    {
        reason = "Someone with a higher rank set this.";
    }

    if (reason == "") return TRUE;
    send_denied(id, reason);

    return FALSE;
}

// TRUE when id is not the holder and has a lower rank than whoever put the leash on.
integer is_outranked(key id)
{
    if (!is_leashed()) return FALSE;
    if (g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target) return FALSE;
    if (id == llGetOwner()) return FALSE;

    return outranks((integer)llLinksetDataRead("$leash_rank"), get_rank(id));
}

// TRUE when nothing is leashed, or the wearer started the leash themselves.
integer is_own_leash()
{
    return (!is_leashed() || llLinksetDataRead("$leash_self") == "1");
}

// The locked wearer can't use Face while leashed.
integer is_face_blocked(key id)
{
    if (!is_leashed() || !is_locked_wearer(id)) return FALSE;
    send_denied(id, "The collar is locked tight.");

    return TRUE;
}

// A guest loses the menu when they let go of the leash.
integer has_guest_left(key id)
{
    if (!g_guest) return FALSE;
    if (is_leashed() && g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target) return FALSE;
    llListenRemove(g_menu_listener);
    g_menu_listener = 0;

    return TRUE;
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// LEASH
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

integer is_leashed()
{
    return is_valid_key(g_leash_target);
}

update_leash_state(string str)
{
    list parts = llParseStringKeepNulls(str, ["|"], []);
    g_leash_target = NULL_KEY;
    if (str != "") g_leash_target = (key)llList2String(parts, 0);
    g_leash_mode = (integer)llList2String(parts, 1);
}

// leash.lsl puts the leash on. Everything was checked here.
request_leash(key target, integer mode, integer rank, integer is_follow, key asker)
{
    llMessageLinked(
        LINK_THIS,
        LEASH_SET,
        (string)target + "|" + (string)mode + "|" + (string)rank + "|" + (string)is_follow,
        asker
    );

    if (mode == LEASH_MODE_OBJECT)
    {
        string object_name = llKey2Name(target);
        send_message(asker, "You take the leash and tie it to " + object_name + ".");

        if (asker != llGetOwner())
        {
            send_message(llGetOwner(), get_name_link(asker) + " tied your leash to " + object_name + ".");
        }
    }
}

open_leash_menu(key id, integer guest)
{
    // A chat command opens no menu
    if (guest < 0) return;

    if (id == g_menu_user)
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
    }

    string guest_text = "";
    if (guest) guest_text = "guest";
    llMessageLinked(LINK_THIS, LEASH_MENU, guest_text, id);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// DIALOG BUILDING
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

string get_header()
{
    return "\n" + DIVIDER + "\n\n" +
        "▸ Version: " + llLinksetDataRead("$item_version") + "\n" +
        "▸ Leash\n\n";
}

integer is_list_open()
{
    return (g_menu_stage == STAGE_ANCHOR ||
        g_menu_stage == STAGE_PASS ||
        g_menu_stage == STAGE_FACE ||
        g_menu_stage == STAGE_FOLLOW);
}

// Where the open list is saved in linkset data.
string get_list_prefix()
{
    if (g_menu_stage == STAGE_PASS || g_menu_stage == STAGE_FOLLOW) return "$leash_menu_avatar_";
    if (g_menu_stage == STAGE_FACE) return "$face_menu_";

    return "$anchor_menu_object_";
}

show_list(key id)
{
    string name_key = get_list_prefix() + "name_";
    string what = "objects";
    string footer = "Choose an object to tie the leash to.";
    string title = "▸ Objects\n";

    if (g_menu_stage == STAGE_PASS)
    {
        what = "avatars";
        footer = "Choose who gets the leash.";
        title = "▸ Avatars\n";
    }
    else if (g_menu_stage == STAGE_FOLLOW)
    {
        what = "avatars";
        footer = "Choose who to follow.";
        title = "▸ Follow\n";
    }
    else if (g_menu_stage == STAGE_FACE)
    {
        what = "avatars or objects";
        footer = "Choose what to face.";
        title = "▸ Face\n";
    }

    string description = get_header() + title;
    list buttons = ["Back", "--", "--"];
    if (g_menu_stage == STAGE_ANCHOR) buttons = ["Back", "--", "Custom"];

    integer found = 0;
    integer i;
    for (i = 0; i < MAX_CHOICES; ++i)
    {
        string name = llLinksetDataRead(name_key + (string)i);
        if (name != "")
        {
            description += "  ↳ " + (string)(i + 1) + " → " + name + "\n";
            buttons += [(string)(i + 1)];
            ++found;
        }
        else
        {
            buttons += ["--"];
        }
    }

    if (found == 0) description += "  ↳ No nearby " + what + " found.\n";
    description += "\n" + DIVIDER + "\n" + footer;
    llDialog(id, fit_dialog_text(description), buttons, g_menu_channel);
}

// Looks around first. The sensor event shows what it finds.
open_list(key id, integer stage)
{
    // A chat command opens no list
    if (g_guest < 0) return;
    llListenRemove(g_menu_listener);
    g_menu_listener = llListen(g_menu_channel, "", id, "");
    g_menu_user = id;
    g_menu_stage = stage;
    if (stage == STAGE_ANCHOR) llSensor("", NULL_KEY, PASSIVE | ACTIVE, ANCHOR_RANGE, PI);
    else if (stage == STAGE_FACE) llSensor("", NULL_KEY, AGENT | PASSIVE | ACTIVE, FACE_RANGE, PI);
    else llSensor("", NULL_KEY, AGENT, PASS_RANGE, PI);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ACCEPT OR DECLINE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

ask_consent(key asker, key person, key target, integer mode, integer is_follow)
{
    // A new question replaces the old one, and whoever asked that hears so
    if (g_consent_target != NULL_KEY)
    {
        string old_question = "leash offer";
        if (g_consent_is_follow) old_question = "follow request";
        send_message(
            g_consent_asker,
            "Your " + old_question + " to " + llGetDisplayName(g_consent_person) +
                " was cancelled by a newer one."
        );
    }

    g_consent_target = target;
    g_consent_mode = mode;
    g_consent_rank = get_rank(asker);
    g_consent_is_follow = is_follow;
    g_consent_asker = asker;
    g_consent_person = person;
    g_consent_guest = g_guest;

    if (g_guest >= 0)
    {
        llListenRemove(g_menu_listener);
        g_menu_listener = 0;
    }

    g_consent_channel = -1 - (integer)llFrand(2000000000.0);
    llListenRemove(g_consent_listener);
    g_consent_listener = llListen(g_consent_channel, "", person, "");
    llSetTimerEvent(CONSENT_TIMEOUT);

    string question;
    if (is_follow)
    {
        question = "\n" + get_name_link(asker) + " wants to follow you.\n\nDo you accept?";
        send_message(asker, "Asked to follow " + llGetDisplayName(person) + ". Waiting for them to accept…");
    }
    else
    {
        string whose = get_name_link(llGetOwner()) + "'s";
        if (asker == llGetOwner()) whose = "their";
        question = "\n" + get_name_link(asker) + " wants to hand you " +
            whose + " leash.\n\nDo you accept?";
        send_message(
            asker, "Offered the leash to " + llGetDisplayName(person) + ". Waiting for them to accept…"
        );
    }

    llDialog(person, question, ["Accept", "Decline"], g_consent_channel);
}

// The leash can have changed hands before the answer came.
integer is_still_allowed()
{
    if (!is_leashed()) return TRUE;
    if (g_consent_is_follow) return FALSE;
    if (g_leash_mode == LEASH_MODE_AVATAR && g_consent_asker == g_leash_target) return TRUE;
    if (is_locked_wearer(g_consent_asker)) return is_own_leash();

    // The wearer has no rank to compare while unlocked
    if (g_consent_asker == llGetOwner()) return TRUE;

    return !outranks((integer)llLinksetDataRead("$leash_rank"), g_consent_rank);
}

handle_consent(key id, string msg)
{
    llListenRemove(g_consent_listener);
    g_consent_listener = 0;
    llSetTimerEvent(0.0);
    string what = "the leash";
    if (g_consent_is_follow) what = "your follow";

    if (msg == "Accept" && g_consent_target != NULL_KEY)
    {
        if (!is_still_allowed())
        {
            string reason = "The leash changed hands.";
            if (g_consent_is_follow) reason = "Someone took the leash first.";
            send_error(g_consent_asker, reason + " Nothing changed.");
        }
        else
        {
            // The leash gets the new holder's rank
            integer leash_rank = g_consent_rank;
            if (g_consent_mode == LEASH_MODE_AVATAR && !g_consent_is_follow)
            {
                leash_rank = get_rank(g_consent_target);
            }

            request_leash(g_consent_target, g_consent_mode, leash_rank, g_consent_is_follow, g_consent_asker);
            send_message(g_consent_asker, llGetDisplayName(id) + " accepted " + what + ".");
        }
    }
    else
    {
        send_message(g_consent_asker, llGetDisplayName(id) + " declined " + what + ".");
    }

    g_consent_target = NULL_KEY;
    open_leash_menu(g_consent_asker, g_consent_guest);
}

handle_no_answer()
{
    llListenRemove(g_consent_listener);
    g_consent_listener = 0;
    g_consent_target = NULL_KEY;
    string what = "the leash wasn't passed.";
    if (g_consent_is_follow) what = "you aren't following them.";
    send_message(g_consent_asker, llGetDisplayName(g_consent_person) + " didn't answer, so " + what);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// BUTTONS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// Turns the wearer with RLV.
face_target(key id, key target)
{
    list details = llGetObjectDetails(target, [OBJECT_POS]);
    if (details == [])
    {
        send_error(id, "That's no longer nearby.");
        return;
    }

    if (llGetAgentInfo(llGetOwner()) & AGENT_SITTING) return;

    if (!is_rlv_active())
    {
        send_error(id, "This needs RLV.");
        return;
    }

    vector direction = llList2Vector(details, 0) - llList2Vector(
        llGetObjectDetails(llGetOwner(), [OBJECT_POS]), 0
    );
    direction.z = 0.0;
    if (llVecMag(direction) < 0.01) return;
    llOwnerSay("@setrot:" + (string)llAtan2(direction.x, direction.y) + "=force");
}

handle_list_button(key id, string msg)
{
    if (msg == "Back")
    {
        open_leash_menu(id, g_guest);
        return;
    }

    if (msg == "--")
    {
        open_list(id, g_menu_stage);
        return;
    }

    if (msg == "Custom" && g_menu_stage == STAGE_ANCHOR)
    {
        // The text box answers on its own channel, so an old dialog isn't read as a UUID
        g_menu_stage = STAGE_ANCHOR_CUSTOM;
        llListenRemove(g_menu_listener);
        g_menu_listener = llListen(g_menu_channel - 1, "", id, "");
        llTextBox(id, get_header() + "Paste the UUID of the object to tie the leash to.", g_menu_channel - 1);
        return;
    }

    integer choice = (integer)msg - 1;
    key picked = (key)llLinksetDataRead(get_list_prefix() + "key_" + (string)choice);
    if (choice < 0 || choice >= MAX_CHOICES || !is_valid_key(picked))
    {
        show_list(id);
        return;
    }

    if (g_menu_stage == STAGE_FACE)
    {
        if (is_face_blocked(id))
        {
            open_leash_menu(id, g_guest);
            return;
        }

        face_target(id, picked);
        show_list(id);
        return;
    }

    if (!can_change_leash(id))
    {
        open_leash_menu(id, g_guest);
        return;
    }

    if (g_menu_stage == STAGE_ANCHOR)
    {
        request_leash(picked, LEASH_MODE_OBJECT, get_rank(id), FALSE, id);
        open_leash_menu(id, g_guest);
        return;
    }

    if (g_menu_stage == STAGE_FOLLOW)
    {
        if (is_leashed())
        {
            send_error(id, "Someone already holds the leash.");
            open_leash_menu(id, g_guest);
            return;
        }

        ask_consent(id, picked, picked, LEASH_MODE_AVATAR, TRUE);
        return;
    }

    // Pass
    if (picked == id)
    {
        request_leash(picked, LEASH_MODE_AVATAR, get_rank(id), FALSE, id);
        open_leash_menu(id, g_guest);
        return;
    }

    ask_consent(id, picked, picked, LEASH_MODE_AVATAR, FALSE);
}

handle_anchor_custom(key id, string msg)
{
    key anchor = (key)llToLower(llStringTrim(msg, STRING_TRIM));
    if (!is_valid_key(anchor))
    {
        send_error(id, "That isn't a valid UUID.");
        open_list(id, STAGE_ANCHOR);
        return;
    }

    list details = llGetObjectDetails(anchor, [OBJECT_POS, OBJECT_OWNER, OBJECT_ATTACHED_POINT]);
    if (details == [])
    {
        send_error(id, "That object isn't in this region.");
        open_list(id, STAGE_ANCHOR);
        return;
    }

    if (!can_change_leash(id))
    {
        open_leash_menu(id, g_guest);
        return;
    }

    key wearer = llGetOwner();
    if (llGetAgentSize(anchor) != ZERO_VECTOR)
    {
        // That's a person: ask them, as Pass does
        if ((anchor == wearer) && (id == wearer))
        {
            send_error(id, "You can't hold your own leash.");
        }
        else if (anchor == wearer)
        {
            send_error(id, "The wearer can't hold their own leash.");
        }
        else if (anchor == id)
        {
            request_leash(anchor, LEASH_MODE_AVATAR, get_rank(id), FALSE, id);
        }
        else
        {
            ask_consent(id, anchor, anchor, LEASH_MODE_AVATAR, FALSE);
            return;
        }

        open_leash_menu(id, g_guest);
        return;
    }

    key object_owner = llList2Key(details, 1);
    integer is_attached = (llList2Integer(details, 2) != 0);
    if (is_attached && object_owner == wearer)
    {
        if (id == wearer) send_error(id, "The leash can't be tied to something you're wearing.");
        else send_error(id, "The leash can't be tied to something the wearer is wearing.");
        open_leash_menu(id, g_guest);
        return;
    }

    // Someone else is wearing it, so they have to accept
    if (is_attached && object_owner != id)
    {
        ask_consent(id, object_owner, anchor, LEASH_MODE_OBJECT, FALSE);
        return;
    }

    request_leash(anchor, LEASH_MODE_OBJECT, get_rank(id), FALSE, id);
    open_leash_menu(id, g_guest);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// EVENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

default
{
    state_entry()
    {
        g_menu_channel = -1 - (integer)llFrand(2000000000.0);
        llMessageLinked(LINK_THIS, LEASH_CONFIG_REQUEST_UPDATE, "", NULL_KEY);
    }

    listen(integer channel, string name, key id, string msg)
    {
        if (channel == g_consent_channel)
        {
            handle_consent(id, msg);
            return;
        }

        if ((channel != g_menu_channel && channel != g_menu_channel - 1) || id != g_menu_user)
        {
            return;
        }

        // The text box and the lists answer on different channels
        if ((channel == g_menu_channel - 1) != (g_menu_stage == STAGE_ANCHOR_CUSTOM)) return;

        // Without access, only the holder keeps the list, as a guest
        if (!g_guest && !has_access(id))
        {
            if (!(is_leashed() && g_leash_mode == LEASH_MODE_AVATAR && id == g_leash_target))
            {
                send_denied(id, "You don't have access to this collar.");
                llListenRemove(g_menu_listener);
                g_menu_listener = 0;
                return;
            }

            g_guest = TRUE;
        }

        if (has_guest_left(id))
        {
            send_denied(id, "You don't have access to this collar.");
            return;
        }

        if (g_menu_stage == STAGE_ANCHOR_CUSTOM) handle_anchor_custom(id, msg);
        else handle_list_button(id, msg);
    }

    link_message(integer sender, integer num, string str, key id)
    {
        if (num == LEASH_PICK_MENU)
        {
            g_guest = (integer)llList2String(llParseStringKeepNulls(str, ["|"], []), 1);
            integer stage = STAGE_PASS;
            if (llSubStringIndex(str, "anchor|") == 0) stage = STAGE_ANCHOR;
            else if (llSubStringIndex(str, "face|") == 0) stage = STAGE_FACE;
            else if (llSubStringIndex(str, "follow|") == 0) stage = STAGE_FOLLOW;
            open_list(id, stage);
        }
        else if (num == LEASH_STATE)
        {
            update_leash_state(str);
        }
        else if (num == MEMORY_REPORT)
        {
            report_memory(str);
        }
        else if (num == CHAT_COMMAND)
        {
            // A chat command with a UUID. Without one, it's just talking
            list words = llParseString2List(llToLower(str), [" "], []);
            string command = llList2String(words, 0);
            string target = llList2String(words, 1);

            if (command == "anchor" || command == "pass")
            {
                if ((key)target)
                {
                    integer old_guest = g_guest;
                    g_guest = -1;

                    if (command == "pass" && llGetAgentSize((key)target) == ZERO_VECTOR)
                    {
                        send_error(id, "That UUID isn't an avatar in this region.");
                    }
                    else
                    {
                        handle_anchor_custom(id, target);
                    }

                    g_guest = old_guest;
                }
            }
        }
    }

    timer()
    {
        llSetTimerEvent(0.0);
        if (g_consent_listener) handle_no_answer();
    }

    sensor(integer detected)
    {
        if (!is_list_open()) return;
        string prefix = get_list_prefix();
        string name_key = prefix + "name_";
        string id_key = prefix + "key_";

        key wearer = llGetOwner();
        integer count = 0;
        integer i;

        for (i = 0; i < detected; ++i)
        {
            key found_id = llDetectedKey(i);
            if (count < MAX_CHOICES && found_id != wearer)
            {
                string name = llDetectedName(i);
                if (llDetectedType(i) & AGENT) name = llGetDisplayName(found_id);
                llLinksetDataWrite(name_key + (string)count, llGetSubString(name, 0, MAX_NAME_LENGTH - 1));
                llLinksetDataWrite(id_key + (string)count, (string)found_id);
                ++count;
            }
        }

        for (i = count; i < MAX_CHOICES; ++i)
        {
            llLinksetDataDelete(name_key + (string)i);
            llLinksetDataDelete(id_key + (string)i);
        }

        show_list(g_menu_user);
    }

    no_sensor()
    {
        if (!is_list_open()) return;
        llLinksetDataDeleteFound("^\\" + get_list_prefix(), "");
        show_list(g_menu_user);
    }

    changed(integer change)
    {
        if (change & CHANGED_OWNER)
        {
            llLinksetDataDeleteFound("^\\$(anchor_menu_object|leash_menu_avatar|face_menu)_", "");
            llResetScript();
        }
    }
}
