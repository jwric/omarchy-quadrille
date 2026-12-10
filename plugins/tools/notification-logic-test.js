#!/usr/bin/env node
// Assertions for plugins/quadrille.notifications/NotificationLogic.js, the pure half
// of the notification daemon clone: what stays off the screen (Do Not Disturb, a
// fullscreen window), --sticky, repeats under a new id, which window answers an
// action, and that a row keeps its fields through the files it is persisted in.
//
//   node plugins/tools/notification-logic-test.js
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const L = require(path.resolve(__dirname, '../quadrille.notifications/NotificationLogic.js'));
const CRITICAL = 2, NORMAL = 1;
let checks = 0;
const ok = (cond, msg) => { checks++; assert(cond, msg); };
const eq = (a, b, msg) => { checks++; assert.deepEqual(a, b, msg); };

// ---- quiet: Do Not Disturb, or a fullscreen window
const chat = { appName: 'Slack', urgency: CRITICAL };
const action = { appName: 'omarchy-action', urgency: NORMAL };
const cli = { appName: 'notify-send', urgency: CRITICAL };
const cliCalm = { appName: 'notify-send', urgency: NORMAL };
eq(L.quietReason(chat, CRITICAL, false, false), '', 'nothing quiet, everything shows');
eq(L.quietReason(chat, CRITICAL, true, false), 'silenced');
eq(L.quietReason(chat, CRITICAL, false, true), 'fullscreen', 'a chat app calling itself critical does not get over a game');
eq(L.quietReason(chat, CRITICAL, true, true), 'silenced', 'Do Not Disturb is named first');
for (const n of [action, cli]) {
  eq(L.quietReason(n, CRITICAL, true, false), '', 'Omarchy action toasts and CLI alerts pass Do Not Disturb');
  eq(L.quietReason(n, CRITICAL, false, true), '', 'and pass a fullscreen window');
}
eq(L.quietReason(cliCalm, CRITICAL, true, false), 'silenced', 'a bare notify-send is only let through when critical');
eq(L.quietReason(null, CRITICAL, true, false), 'silenced', 'a missing notification is not a bypass');

// ---- --sticky and the sender's pid, from the hints on the wire
ok(L.stickyFromHints({ 'omarchy-sticky': true }));
ok(L.stickyFromHints({ 'omarchy-sticky': 1 }));
for (const v of [false, 0, 'true', 'false', '1', null, undefined]) ok(!L.stickyFromHints({ 'omarchy-sticky': v }), `sticky ${v}`);
ok(!L.stickyFromHints(undefined) && !L.stickyFromHints({}));
eq(L.senderPidFromHints({ 'sender-pid': 4242 }), 4242);
eq(L.senderPidFromHints({ 'sender-pid': '4242' }), 4242);
for (const v of [0, -5, 'abc', NaN, undefined]) eq(L.senderPidFromHints({ 'sender-pid': v }), 0, `pid ${v}`);

const snap = L.snapshotOf({ id: 7, appName: 'Agents', summary: 'Ready', body: 'go', urgency: 0,
  hints: { 'omarchy-sticky': true, 'sender-pid': 99, 'omarchy-glyph': 'G' } }, 1000);
ok(snap.sticky === true && snap.senderPid === 99 && snap.glyph === 'G' && snap.timestamp === 1000);
const plain = L.snapshotOf({ id: 8, appName: 'x', summary: 's', urgency: 1, hints: {} }, 1);
ok(plain.sticky === false && plain.senderPid === 0, 'a plain notification is neither');

// ---- an in-place update writes both through, and a change in either is a change
ok(L.popupRoles().includes('sticky') && L.popupRoles().includes('senderPid'));
ok(L.popupRowChanged(plain, { ...plain, sticky: true }), 'turning sticky is an update');
ok(!L.popupRowChanged(plain, { ...plain }), 'the same row is not');

// ---- persisted, restored and replayed rows keep every field a row carries (a ListModel
// takes its roles from the first row and drops the keys later ones lack)
const roles = Object.keys(snap).filter(k => k !== 'id').sort();
const stored = JSON.parse(L.serializePopup(snap, NORMAL));
ok(stored.sticky === true && stored.senderPid === 99, 'the file keeps both');
const restored = L.parsePopupFiles(L.serializePopup(snap, NORMAL) + '\n', NORMAL)[0];
ok(restored.sticky === true && restored.senderPid === 99, 'and so does the restore');
eq(Object.keys(restored).filter(k => !['id', 'deadline'].includes(k)).sort(), roles, 'a restored row has the roles a fresh one has');
const old = L.historyEntry({ originalId: 3, app: 'a', summary: 's', timestamp: 5 }, NORMAL);
ok(old.sticky === false && old.senderPid === 0, 'a row written before --sticky reads back as neither');
eq(Object.keys(old).sort(), Object.keys(L.historyEntry(snap, NORMAL)).sort());

// ---- the same words under a new id are one card, for two seconds
const a = { app: 'Chrome', summary: 'Meeting', body: 'in 5 minutes', execArgv: '', timestamp: 10000 };
ok(L.isDuplicate({ ...a, timestamp: 10150 }, a), 'a tab firing its own copy');
ok(L.isDuplicate({ ...a, timestamp: 12000 }, a), 'up to the window');
ok(!L.isDuplicate({ ...a, timestamp: 12001 }, a), 'past it, the same words are a second message');
ok(L.isDuplicate({ ...a, timestamp: 8500 }, a), 'either way round');
for (const field of ['app', 'summary', 'body', 'execArgv'])
  ok(!L.isDuplicate({ ...a, [field]: 'other' }, a), `a different ${field} is another message`);
ok(L.isDuplicate({ ...a, image: '/tmp/a.png', id: 2 }, { ...a, image: '/tmp/b.png', id: 1 }), 'each copy has its own temporary image');
ok(!L.isDuplicate(null, a) && !L.isDuplicate(a, undefined));

// ---- what a sender offers besides the click
const acts = [{ identifier: 'default', text: 'View' }, { identifier: 'reply', text: 'Reply' },
  { identifier: 'settings', text: 'Settings' }, { identifier: 'x', text: 'Settings' }, { identifier: '', text: 'Nameless' },
  { identifier: 'mute' }, { identifier: 'long', text: 'x'.repeat(300) }];
eq(L.senderActions(acts).map(x => x.id), ['reply', 'mute', 'long'], 'not the click, not Settings, not a blank id');
eq(L.senderActions(acts)[1], { id: 'mute', text: 'mute' }, 'a missing label is the id');
eq(L.senderActions(acts)[2].text.length, 256);
eq(L.senderActions(undefined), []);
eq(L.senderActions(Array.from({ length: 40 }, (_, i) => ({ identifier: 'a' + i }))).length, 16, 'bounded');

// ---- which window answers an action
const win = (wmClass, pid) => ({ wmClass, pid, address: '0x1' });
ok(L.windowMatchesSender(win('anything', 321), { pid: 321, app: 'Whatever' }), 'by pid');
ok(!L.windowMatchesSender(win('anything', 322), { pid: 321, app: '' }));
ok(L.windowMatchesSender(win('org.telegram.desktop', 1), { app: 'Telegram Desktop' }), 'app name and class agree once squashed');
ok(L.windowMatchesSender(win('signal', 1), { app: 'Signal' }));
ok(L.windowMatchesSender(win('Slack', 1), { app: 'slack' }));
ok(!L.windowMatchesSender(win('foo', 1), { app: 'football' }), 'a short class is not a match');
ok(!L.windowMatchesSender(win('kitty', 1), { app: 'Signal' }));
ok(!L.windowMatchesSender(win('signal', 1), { app: 'sig' }), 'nor a short name');
ok(!L.windowMatchesSender(win('', 1), { app: '' }) && !L.windowMatchesSender(null, { app: 'Signal' }) && !L.windowMatchesSender(win('signal', 1), null));

// ---- the service names what it needs from this file
const service = fs.readFileSync(path.resolve(__dirname, '../quadrille.notifications/Service.qml'), 'utf8');
for (const m of service.matchAll(/NotificationLogic\.(\w+)\(/g)) ok(typeof L[m[1]] === 'function', `Service.qml calls NotificationLogic.${m[1]}`);

console.log(`notification logic: ${checks} checks passed`);
