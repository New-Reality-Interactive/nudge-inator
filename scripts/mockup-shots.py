#!/usr/bin/env python3
"""Screenshots of a mockup's screens in headless Chrome, named as scripts/screenshots.sh names the
app's, so each pair can be compared (scripts/contact-sheet.sh). The screens are the mockup
template's (docs/mockups/*-mockup-template), so a version or change mockup copied from it keeps
working. A screen it doesn't know is added to SCREENS: the JavaScript that shows it in the mockup, and how many
pages.

Usage: scripts/mockup-shots.py <mockup folder> <out folder> [screen ...]
Writes <out>/<portrait|landscape|largest-text>/<screen>[-<page>].png. Needs Google Chrome.
"""
import os, subprocess, sys, tempfile, urllib.parse

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# Runs the snippet in the page's URL hash once the mockup has loaded.
HOOK = """
if (location.hash.length > 1) { try { (0, eval)(decodeURIComponent(location.hash.slice(1))); } catch (e) { document.body.prepend(String(e)); } }
</script>"""
# Scrolls the top layer (a sheet, or the screen) down by k screens.
SCROLL = """function __scroll(k){const top=document.getElementById('sheet').innerHTML.trim()?document.getElementById('sheet'):main;
const els=[top,...top.querySelectorAll('*')].filter(e=>e.scrollHeight>e.clientHeight+4&&getComputedStyle(e).overflowY!='visible');
els.forEach(e=>{e.scrollTop=k*e.clientHeight*0.8});}"""
# Screen name: (JavaScript that shows it, pages to scroll through).
SCREENS = {
  "now": ("", 3),
  "details-nudging": ("push({kind:'rem',id:'r1'})", 4),
  "form-edit-locked": ("openEditor('r1')", 4),
  "details-coming-up": ("push({kind:'rem',id:'r3'})", 4),
  "myday": ("state.tab='day';nav()", 3),
  "myday-filter": ("state.tab='day';nav();openDayFilter()", 1),
  "tags": ("state.tab='tags';nav()", 2),
  "tag-home": ("state.tab='tags';nav();push({kind:'tag',id:'home'})", 2),
  "tag-details": ("state.tab='tags';nav();push({kind:'tagdetails',id:'home'})", 1),
  "tag-details-none": ("state.tab='tags';nav();push({kind:'tagdetails',id:'yoga'})", 1),
  "tag-swipe": ("state.tab='tags';nav();revealTagSwipe('home')", 1),
  "tag-deleted": ("state.tab='tags';nav();push({kind:'tagdetails',id:'yoga'});tags=tags.filter(t=>t.id!=='yoga');render()", 1),
  "tags-edit": ("state.tab='tags';state.tagEdit=true;nav()", 1),
  "tag-new": ("state.tab='tags';nav();openTagSheet()", 1),
  "settings": ("state.tab='settings';nav()", 3),
  "settings-how-it-nudges": ("state.tab='settings';nav();push({kind:'hin'})", 4),
  "form-new": ("openEditor()", 4),
  "form-tags": ("openEditor();state.sheet.page='tags';render()", 1),
  "form-repeat": ("openEditor();document.querySelector('[data-sheet-page=repeat]').click()", 2),
  "form-custom": ("openEditor();const o=document.querySelector('[data-sheet-page=repeat]');if(o){o.click();document.querySelector('[data-repeat=custom]').click()}else{CLICK.repeat('custom');CLICK.sheetPage('custom')}", 3),
  # The Repeat menu (#283). Only a mockup with it draws these; its form has no Repeat page, so form-repeat is for older mockups.
  "form-repeat-menu": ("openEditor();CLICK.repeatMenu()", 1),
  "form-repeat-custom": ("openEditor();CLICK.repeat('custom')", 2),
  # End Repeat (#287). Only a mockup with it draws these.
  "form-end-menu": ("openEditor();CLICK.repeat('weekly');CLICK.endMenu()", 1),
  "form-end-after": ("openEditor();CLICK.repeat('weekly');CLICK.end('count')", 2),
  "form-end-date": ("openEditor();CLICK.repeat('weekly');CLICK.end('until')", 2),
  "form-end-custom": ("openEditor();CLICK.repeat('custom');CLICK.end('count')", 2),
  "form-end-too-early": ("openEditor();CLICK.repeat('weekly');CLICK.end('until');state.sheet.draft.end.until='2026-09-01';render()", 2),
  "onboarding": ("state.sheet={kind:'onboard'};render()", 1),
  # Welcome after five turns to landscape and back (#555): the same screen.
  "onboarding-rotated": ("state.sheet={kind:'onboard'};render()", 1),
  "banner-notifications-off": ("perm.notifications=false;render()", 4),
  "settings-notifications-off": ("perm.notifications=false;state.tab='settings';nav()", 2),
  "banner-alarms-off": ("perm.alarms=false;render()", 3),
  "settings-alarms-off": ("perm.alarms=false;state.tab='settings';nav()", 1),
  "banner-time-sensitive-off": ("perm.timeSensitive=false;render()", 1),
  # Settings' Badges row (icon-badge #85). A mockup without it draws Settings with no Badges row.
  "settings-badges-off": ("perm.badges='denied';state.tab='settings';nav()", 2),
  "settings-badges-not-set": ("perm.badges='notDetermined';state.tab='settings';nav()", 2),
  # Pace and strength (enhancement-pace).
  "details-relentless": ("push({kind:'rem',id:'r7'})", 4),
  "form-new-escalating": ("openEditor();state.sheet.draft.pace='escalating';render()", 4),
  "form-new-consistent": ("openEditor();state.sheet.draft.pace='consistent';state.sheet.draft.wait=10;render()", 4),
  "form-new-relentless": ("openEditor();state.sheet.draft.strength='relentless';render()", 4),
  # The Filter button's badge at counts the seed can't reach.
  "myday-badge-12": ("prefs.badgeCount='12';state.tab='day';state.dayFilter.ids=[tags[0].id];nav()", 1),
  "myday-badge-999": ("prefs.badgeCount='999';state.tab='day';state.dayFilter.ids=[tags[0].id];nav()", 1),
  # Six tags in the tokens' three rows, and the
  # Filter button's menu with them chosen.
  "myday-tokens-6": ("state.tab='day';state.dayFilter.ids=tags.slice(0,6).map(t=>t.id);nav()", 1),
  "myday-filter-menu": ("state.tab='day';state.dayFilter.ids=tags.slice(0,6).map(t=>t.id);nav();showFilterMenu(document.querySelector('[data-dayfilter]'))", 1),
  # The filter sheet with one tag (Match disabled) and two (Match working).
  "myday-filter-1": ("state.tab='day';state.dayFilter.ids=sortTags(tags).slice(0,1).map(t=>t.id);nav();openDayFilter()", 1),
  "myday-filter-2": ("state.tab='day';state.dayFilter.ids=sortTags(tags).slice(0,2).map(t=>t.id);nav();openDayFilter()", 1),
  "settings-default-pace": ("state.tab='settings';nav();push({kind:'defpace'})", 1),
  "settings-how-it-nudges-escalating": ("settings.defaultPace={pace:'escalating',wait:10};state.tab='settings';nav();push({kind:'hin'})", 4),
  # Settings' About page.
  "settings-about": ("state.tab='settings';nav();push({kind:'about'})", 2),
  # The Reminders tab (reminders-tab #107). Only a mockup with that tab draws these.
  "reminders": ("state.tab='rems';nav()", 3),
  "reminders-newest": ("state.tab='rems';state.rems.sort.dir='desc';nav()", 1),
  "reminders-sort-menu": ("state.tab='rems';nav();showSortMenu(document.querySelector('[data-remsort]'))", 1),
  "reminders-due-date": ("state.tab='rems';state.rems.sort.by='due';nav()", 2),
  "reminders-status-nudging": ("state.tab='rems';state.rems.filter.status=['NUDGING'];nav()", 1),
  "reminders-status-missed": ("state.tab='rems';state.rems.filter.status=['MISSED'];nav()", 1),
  "reminders-search": ("state.tab='rems';state.rems.q='pill';nav()", 1),
  "reminders-filter-badge": ("state.tab='rems';state.rems.filter.strength=['firm'];state.rems.filter.tags.ids=['home'];nav()", 1),
  "reminders-filter-menu": ("state.tab='rems';state.rems.filter.strength=['firm'];nav();showRemFilterMenu(document.querySelector('[data-remfilter]'))", 1),
  "reminders-filter": ("state.tab='rems';nav();openRemFilter()", 3),
  "reminders-filter-chosen": ("state.tab='rems';nav();openRemFilter();Object.assign(state.sheet.draft,{status:['ACKED','MISSED'],strength:['firm'],from:'2026-09-21',to:'2026-09-28'});state.sheet.draft.tags.ids=['home','money'];render()", 3),
  "reminders-swipe-nudging": ("state.tab='rems';nav();setTimeout(()=>revealSwipe(firstRow('NUDGING')),10)", 1),
  "reminders-swipe-other": ("state.tab='rems';nav();setTimeout(()=>revealSwipe(firstRow('UPCOMING')),10)", 1),
  "reminders-delete": ("state.tab='rems';nav();setTimeout(()=>{revealSwipe('r4');document.querySelector('[data-rid=r4] .swipe-act.del').click()},10)", 1),
  "reminders-after-done": ("state.tab='rems';nav();ack('o1');render()", 1),
  "reminders-empty": ("reminders=[];occurrences=[];state.tab='rems';nav()", 1),
  "reminders-no-match-search": ("state.tab='rems';state.rems.q='zebra';nav()", 1),
  "reminders-no-match-status": ("state.tab='rems';state.rems.filter.status=['NUDGING'];state.rems.q='plants';nav()", 1),
  "reminders-no-match-filters": ("state.tab='rems';state.rems.filter.strength=['relentless'];state.rems.filter.tags.none=true;nav()", 1),
  "reminders-new": ("state.tab='rems';nav();openEditor()", 1),
  # The Tags tab's tools (reminders-tab #138). Only a mockup with them draws these.
  "tags-footer": ("state.tab='tags';nav();setTimeout(()=>{main.scrollTop=main.scrollHeight},150)", 1),
  "tags-sort-menu": ("state.tab='tags';nav();showTagSortMenu(document.querySelector('[data-tagsort]'))", 1),
  "tags-sort-z-a": ("state.tab='tags';state.tagList.sort={by:'name',dir:'desc'};nav()", 1),
  "tags-sort-most": ("state.tab='tags';state.tagList.sort={by:'count',dir:'desc'};nav()", 1),
  "tags-sort-fewest": ("state.tab='tags';state.tagList.sort={by:'count',dir:'asc'};nav()", 1),
  "tags-search": ("state.tab='tags';state.tagList.q='home';nav()", 1),
  "tags-filter-badge": ("state.tab='tags';state.tagList.filter.noReminders=true;nav()", 1),
  "tags-filter-menu": ("state.tab='tags';state.tagList.filter.noReminders=true;nav();showTagFilterMenu(document.querySelector('[data-tagfilter]'))", 1),
  "tags-filter": ("state.tab='tags';nav();openTagFilter()", 1),
  "tags-filter-changed": ("state.tab='tags';nav();openTagFilter();state.sheet.draft.noReminders=true;render()", 1),
  "tags-filter-discard": ("state.tab='tags';nav();openTagFilter();state.sheet.draft.noReminders=true;render();pressed=document.querySelector('[data-sheet-cancel]');cancelSheet()", 1),
  "tags-swipe": ("state.tab='tags';nav();setTimeout(()=>revealTagSwipe('appointments'),10)", 1),
  "tags-delete": ("state.tab='tags';nav();confirmDeleteTag(tagById('home'))", 1),
  "tags-delete-unused": ("state.tab='tags';nav();confirmDeleteTag(tagById('yoga'))", 1),
  "tags-rename": ("state.tab='tags';nav();openTagSheet('home')", 1),
  "tags-empty": ("for(const r of reminders)r.tagIds=[];tags=[];state.tab='tags';nav()", 1),
  "tags-no-match-search": ("state.tab='tags';state.tagList.q='zebra';nav()", 1),
  "tags-no-match-filter": ("for(const t of tags)if(!tagStats(t.id).count)remById('r14').tagIds.push(t.id);state.tab='tags';state.tagList.filter.noReminders=true;nav()", 1),
  "tags-no-match-both": ("state.tab='tags';state.tagList.q='zebra';state.tagList.filter.noReminders=true;nav()", 1),
  # Shared reminders (#183). Only a mockup with them draws these.
  "connections": ("state.tab='settings';nav();push({kind:'conns'})", 1),
  "connections-empty": ("connections=[];state.tab='settings';nav();push({kind:'conns'})", 1),
  "connection": ("state.tab='settings';nav();push({kind:'conn',id:'maya'})", 2),
  "connection-invited": ("state.tab='settings';nav();push({kind:'inv',id:'priya'})", 1),
  "invite-hint": ("openInvite('1')", 1),
  "invite-sheet": ("openInvite('1')", 1),
  "invite-accepted": ("showAccepted()", 1),
  "disconnect": ("state.sheet={kind:'disconnect',id:'maya',choice:'remove'};render()", 1),
  "disconnect-other-person": ("state.sheet={kind:'disconnect',id:'maya',choice:'remove',other:true};render()", 1),
  "account-changed": ("changeAccount()", 1),
  "form-send-to": ("openEditor();state.sheet.draft.to=['maya'];render()", 1),
  "form-send-to-page": ("openEditor();state.sheet.page='sendto';state.sheet.draft.to=['maya'];render()", 1),
  "form-received": ("openEditor('rc2')", 2),
  "received-nudging": ("push({kind:'rem',id:'rc1'})", 3),
  "received-changed": ("push({kind:'rem',id:'rc2'})", 3),
  "received-waiting": ("push({kind:'rem',id:'rc3'})", 3),
  "received-canceled": ("push({kind:'rem',id:'rc4'})", 3),
  "sent": ("state.tab='rems';state.remsView='sent';nav()", 2),
  "sent-details": ("state.tab='rems';state.remsView='sent';nav();push({kind:'sent',id:'s1'})", 3),
  "sent-no-connections": ("connections=[];sent=[];state.tab='rems';state.remsView='sent';nav()", 1),
  "sent-nothing-sent": ("sent=[];state.tab='rems';state.remsView='sent';nav()", 1),
  "sent-search": ("state.tab='rems';state.remsView='sent';state.sentTools.q='book';nav()", 1),
  "sent-filter": ("state.tab='rems';state.remsView='sent';nav();openSentFilter()", 2),
  "sent-filter-badge": ("state.tab='rems';state.remsView='sent';state.sentTools.filter.people=['maya'];state.sentTools.filter.strength=['firm'];nav()", 1),
  "sent-sort-menu": ("state.tab='rems';state.remsView='sent';nav();showSortMenu(document.querySelector('[data-sentsort]'),state.sentTools,'[data-sentsort]')", 1),
  "sent-no-match": ("state.tab='rems';state.remsView='sent';state.sentTools.q='zebra';nav()", 1),
  # Swipe to Edit on Sent (#429). Only a mockup with it draws these.
  "sent-swipe": ("state.tab='rems';state.remsView='sent';nav();setTimeout(()=>revealRow('[data-sid]'),10)", 1),
  "sent-delete": ("state.tab='rems';state.remsView='sent';nav();setTimeout(()=>{revealRow('[data-sid]');document.querySelector('[data-sid] .swipe-act.del').click()},10)", 1),
  "reminders-filter-from-others": ("state.tab='rems';state.rems.filter.fromOthers=true;nav()", 1),
  "myday-filter-from-others": ("state.tab='day';state.dayFilter.fromOthers=true;nav()", 1),
  "sharing-paused": ("sharing.icloud='none';state.tab='settings';nav();push({kind:'conns'})", 1),
  "sharing-offline": ("sharing.offline=true;state.tab='rems';state.remsView='sent';nav()", 1),
  "form-send-to-paused": ("sharing.icloud='none';openEditor()", 1),
  "invite-already-connected": ("openInvite('1');CLICK.cksug('maya.torres@icloud.com|Maya Torres');CLICK.invitesend()", 1),
  "notification-arrival": ("showSharedNotification('Take your allergy pill','From Maya Torres · Relentless: rings an alarm until you mark it done')", 1),
  "notification-changed": ("showSharedNotification('Call the plumber before noon','Maya Torres changed this: due time changed from 9:00 AM to 11:30 AM')", 1),
  "notification-done": ("showSharedNotification('Book the vet','Maya Torres marked it Done')", 1),
  "notification-removed": ("showSharedNotification('Pick up the groceries','Maya Torres removed it')", 1),
  "notification-missed": ("showSharedNotification('Sign the lease renewal','Missed: Maya Torres didn\\'t mark it Done')", 1),
  # The Sharing switch (#386). Only a mockup with it draws these.
  "settings-sharing-off": ("startSharing(false);state.tab='settings';nav()", 1),
  "sharing-off-confirm": ("state.sheet={kind:'sharingoff',choice:'remove'};render()", 1),
  "sharing-off-invite": ("startSharing(false);openInviteLink()", 1),
  "reminders-sharing-off": ("startSharing(false);state.tab='rems';nav()", 3),
  "now-sharing-off": ("startSharing(false);state.tab='now';nav()", 3),
  "form-sharing-off": ("startSharing(false);openEditor()", 4),
  # Share Activity (#397). Only a mockup with it draws these.
  "share-activity": ("state.tab='settings';nav();push({kind:'activity'})", 3),
  "share-activity-empty": ("activity=[];state.tab='settings';nav();push({kind:'activity'})", 1),
  # Alarm sound (#223). Only a mockup with it draws these; form-new, form-new-relentless,
  # form-edit-locked and form-received show the Sound row too.
  "form-sound-off": ("openEditor();state.sheet.draft.breakThrough=false;render()", 4),
  "form-sound-gentle": ("openEditor();state.sheet.draft.strength='gentle';render()", 4),
  "form-sound-picker": ("openEditor();CLICK.sheetPage('sound')", 1),
  "form-sent-edit": ("state.tab='rems';nav();openEditor('s1')", 4),
  # A copy arrives with the recipient's Default Alarm Sound, set to Bell so it shows.
  "form-received-arrive": ("settings.defaultSound='bell';document.getElementById('c-as-arrive').click()", 2),
  "settings-default-sound": ("state.tab='settings';nav();push({kind:'defsound'})", 1),
  # Details tone and Use for All (#456). Only a mockup with it draws these; details-relentless
  # and details-received show the Sound row too.
  "details-sound": ("document.getElementById('c-dt-firm').click()", 2),
  "details-sound-off": ("document.getElementById('c-dt-firmoff').click()", 2),
  "details-received-sound": ("document.getElementById('c-dt-received').click()", 3),
  "settings-use-for-all": ("document.getElementById('c-dt-useall').click()", 2),
  "settings-use-for-all-confirm": ("document.getElementById('c-dt-confirm').click()", 1),
  "settings-use-for-all-confirm-one": ("document.getElementById('c-dt-one').click()", 1),
  "settings-use-for-all-done": ("document.getElementById('c-dt-same').click()", 2),
  # Tutorials (#465). Only a mockup with it draws these; settings shows the section too.
  "settings-tutorials": ("setTimeout(()=>document.getElementById('c-tt-section').click(),200)", 1),
  "settings-how-alarm-sounds-work": ("document.getElementById('c-tt-sound').click()", 3),
  # Tutorial sheets: each tutorial is a paged sheet. Only a mockup with them draws these.
  "tutorial-how-it-nudges-p1": ("setTimeout(()=>{document.getElementById('c-tt-hin').click();state.sheet.page=0;render()},200)", 1),
  "tutorial-how-it-nudges-p2": ("setTimeout(()=>{document.getElementById('c-tt-hin').click();state.sheet.page=1;render()},200)", 3),
  "tutorial-how-it-nudges-p3": ("setTimeout(()=>{document.getElementById('c-tt-hin').click();state.sheet.page=2;render()},200)", 3),
  "tutorial-how-it-nudges-p4": ("setTimeout(()=>{document.getElementById('c-tt-hin').click();state.sheet.page=3;render()},200)", 3),
  "tutorial-how-alarm-sounds-work-p1": ("setTimeout(()=>{document.getElementById('c-tt-sound').click();state.sheet.page=0;render()},200)", 1),
  "tutorial-how-alarm-sounds-work-p2": ("setTimeout(()=>{document.getElementById('c-tt-sound').click();state.sheet.page=1;render()},200)", 1),
  "tutorial-how-alarm-sounds-work-p3": ("setTimeout(()=>{document.getElementById('c-tt-sound').click();state.sheet.page=2;render()},200)", 1),
  # The Missed note (#369). Only a mockup with it draws these; now and myday show it too.
  "now-last-24-hours": ("setTimeout(()=>document.getElementById('c-mn-now').click(),200)", 1),
  "details-missed-held": ("setTimeout(()=>document.getElementById('c-mn-details').click(),200)", 3),
  # The Quiet Hours page (#370, #371). Only a mockup with it draws these; settings shows its row too.
  "quiet-hours": ("setTimeout(()=>document.getElementById('c-qh-page').click(),200)", 1),
  "quiet-hours-several": ("setTimeout(()=>document.getElementById('c-qh-many').click(),200)", 1),
  "settings-quiet-hours-active": ("setTimeout(()=>document.getElementById('c-qh-running').click(),200)", 1),
  "quiet-hours-now":("setTimeout(()=>document.getElementById('c-qh-now').click(),200)", 1),
  "quiet-hours-empty":("setTimeout(()=>document.getElementById('c-qh-empty').click(),200)", 1),
  "quiet-hours-add": ("setTimeout(()=>document.getElementById('c-qh-add').click(),200)", 2),
  "quiet-hours-edit": ("setTimeout(()=>document.getElementById('c-qh-edit').click(),200)", 2),
  "quiet-hours-same": ("setTimeout(()=>document.getElementById('c-qh-same').click(),200)", 1),
  "quiet-hours-no-days": ("setTimeout(()=>document.getElementById('c-qh-nodays').click(),200)", 2),
  "quiet-hours-duplicate": ("setTimeout(()=>document.getElementById('c-qh-dup').click(),200)", 1),
  "quiet-hours-delete":("setTimeout(()=>document.getElementById('c-qh-delete').click(),200)", 1),
  # The holding banner (#499), with Quiet Now on. Only a mockup with it draws these.
  "now-quiet-now-banner": ("setTimeout(()=>document.getElementById('c-qb-now').click(),200)", 1),
  "myday-quiet-now-banner": ("setTimeout(()=>document.getElementById('c-qb-day').click(),200)", 1),
  "reminders-quiet-now-banner": ("setTimeout(()=>document.getElementById('c-qb-rems').click(),200)", 1),
  # How Quiet Hours Work (#468). Only a mockup with it draws these.
  "tutorial-how-quiet-hours-work-p1": ("setTimeout(()=>{document.getElementById('c-qt-sheet').click();state.sheet.page=0;render()},200)", 1),
  "tutorial-how-quiet-hours-work-p2": ("setTimeout(()=>{document.getElementById('c-qt-sheet').click();state.sheet.page=1;render()},200)", 1),
  "tutorial-how-quiet-hours-work-p3": ("setTimeout(()=>{document.getElementById('c-qt-sheet').click();state.sheet.page=2;render()},200)", 1),
  "tutorial-how-quiet-hours-work-p4": ("setTimeout(()=>{document.getElementById('c-qt-sheet').click();state.sheet.page=3;render()},200)", 1),
  # My Day on another day (#374, #375). Only a mockup with it draws these.
  "myday-yesterday": ("setTimeout(()=>document.getElementById('c-od-yesterday').click(),200)", 3),
  "myday-tomorrow": ("setTimeout(()=>document.getElementById('c-od-tomorrow').click(),200)", 3),
  # Pro (#476, #540, #544). Only a mockup with it draws these. The walk's simulator has no
  # product, so its Invite sheet shows the Pro screen with no price.
  "app-store-8-pro": ("showPro({})", 1),
  "pro-no-price": ("showPro({price:'none'})", 1),
  "pro-owned": ("showPro({owned:true})", 1),
  "invite-sheet-pro": ("startSharing(true);Object.assign(pro,{owned:false,price:'none'});state.tab='settings';nav();openInvite('1')", 1),
  "app-store-5-send-to": ("sendToFor({owned:true})", 1),
  "form-send-to-pro": ("sendToFor({})", 1),
}
# Variant: JavaScript that sets it up.
VARIANTS = {"portrait": "", "landscape": "setOrientation(true);", "largest-text": "document.documentElement.dataset.type='ax5';"}


def main():
    mockup, out, only = sys.argv[1], sys.argv[2], set(sys.argv[3:])
    html = open(os.path.join(mockup, "index.html")).read()
    end = html.rindex("</script>")
    copy = os.path.join(tempfile.mkdtemp(), "index.html")
    with open(copy, "w") as f:
        f.write(html[:end] + HOOK + html[end + len("</script>"):])
    for variant, setup in VARIANTS.items():
        folder = os.path.join(out, variant)
        os.makedirs(folder, exist_ok=True)
        width, height = (960, 520) if variant == "landscape" else (520, 960)
        for name, (show, pages) in SCREENS.items():
            if only and name not in only:
                continue
            for page in range(pages):
                suffix = f"-{page + 1}" if pages > 1 else ""
                # Light, as scripts/screenshots.sh sets the simulators, whatever this Mac's appearance.
                code = (SCROLL + "document.documentElement.dataset.theme='light';"
                        + "document.querySelector('aside').style.display='none';" + setup
                        + f"setDevice(device.id);render();{show};render();setTimeout(()=>__scroll({page}),50)")
                subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                                "--virtual-time-budget=2000", f"--screenshot={folder}/{name}{suffix}.png",
                                f"--window-size={width},{height}", f"file://{copy}#" + urllib.parse.quote(code)],
                               capture_output=True)
    print(out)


main()
