import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';

const REFRESH_INTERVAL_SEC = 60;

function pad2(n) {
    return String(n).padStart(2, '0');
}

function formatTime(minuteOfDay) {
    return `${pad2(Math.floor(minuteOfDay / 60))}:${pad2(minuteOfDay % 60)}`;
}

function toMondayWeekday(jsDay) {
    return jsDay === 0 ? 7 : jsDay;
}

function isCalendarRestDay(calendarDays, year, month, day) {
    if (!Array.isArray(calendarDays))
        return false;
    for (const cd of calendarDays) {
        if (cd.year === year && cd.month === month && cd.day === day)
            return Boolean(cd.isRest);
    }
    return false;
}

function getMaxWeekIndex(allClasses, calendarDays) {
    let maxFromClasses = 0;
    for (const cls of allClasses ?? []) {
        for (const w of cls.weeks ?? []) {
            if (w > maxFromClasses)
                maxFromClasses = w;
        }
    }
    let maxFromCalendar = 0;
    for (const cd of calendarDays ?? []) {
        if ((cd.weekIndex ?? 0) > maxFromCalendar)
            maxFromCalendar = cd.weekIndex;
    }
    return Math.max(maxFromClasses, maxFromCalendar, 1);
}

function computeSummerWeekIndex(startYear, startMonth, startDay, now) {
    const start = new Date(startYear, startMonth - 1, startDay, 0, 0, 0);
    const diffDays = Math.floor((now.getTime() - start.getTime()) / 86400000);
    if (diffDays < 0)
        return 1;
    return Math.floor(diffDays / 7) + 1;
}

function getWeekIndexForDate(calendarDays, maxWeek, year, month, day) {
    if (!Array.isArray(calendarDays) || calendarDays.length === 0)
        return null;

    for (const cd of calendarDays) {
        if (cd.year === year && cd.month === month && cd.day === day)
            return cd.weekIndex;
    }

    const today = new Date(year, month - 1, day);
    let baseWeek = 0;
    let minDiff = Number.MAX_SAFE_INTEGER;
    let baseDate = null;

    for (const cd of calendarDays) {
        const d = new Date(cd.year, cd.month - 1, cd.day);
        const diff = Math.abs(today.getTime() - d.getTime());
        if (diff < minDiff) {
            minDiff = diff;
            baseWeek = cd.weekIndex;
            baseDate = d;
        }
    }

    if (!baseWeek || !baseDate)
        return null;

    const daysDiff = Math.round((today.getTime() - baseDate.getTime()) / 86400000);
    const weeksDiff = Math.round(daysDiff / 7);
    return Math.min(Math.max(baseWeek + weeksDiff, 1), maxWeek);
}

function buildResolvedClasses(todayClasses, allPeriods) {
    const periodMap = new Map();
    for (const p of allPeriods ?? []) {
        periodMap.set(p.periodIndex, p);
    }

    const resolved = [];
    for (const cls of todayClasses) {
        const startPeriod = periodMap.get(cls.startPeriod);
        const endPeriod = periodMap.get(cls.endPeriod);
        if (!startPeriod || !endPeriod)
            continue;
        resolved.push({
            className: cls.className || '',
            locationName: cls.locationName || '',
            teacherName: cls.teacherName || '',
            startMinute: startPeriod.startMinute,
            endMinute: endPeriod.endMinute,
        });
    }
    resolved.sort((a, b) => a.startMinute - b.startMinute);
    return resolved;
}

export default class BeikeNextExtension extends Extension {
    enable() {
        this._dataDir = GLib.build_filenamev([GLib.get_user_data_dir(), 'beike_next']);
        this._dataPath = GLib.build_filenamev([this._dataDir, 'widget.json']);
        this._fileMonitor = null;
        this._debounceId = 0;
        this._timerId = 0;

        this._indicator = new PanelMenu.Button(0.5, this.metadata.name, false);
        this._icon = new St.Icon({
            icon_name: 'x-office-calendar-symbolic',
            style_class: 'system-status-icon',
        });
        this._indicator.add_child(this._icon);
        Main.panel.addToStatusArea(this.uuid, this._indicator);

        this._startMonitoring();
        this._refresh();

        this._timerId = GLib.timeout_add_seconds(
            GLib.PRIORITY_DEFAULT,
            REFRESH_INTERVAL_SEC,
            () => {
                this._refresh();
                return GLib.SOURCE_CONTINUE;
            }
        );
    }

    disable() {
        if (this._timerId) {
            GLib.source_remove(this._timerId);
            this._timerId = 0;
        }
        if (this._debounceId) {
            GLib.source_remove(this._debounceId);
            this._debounceId = 0;
        }
        if (this._fileMonitor) {
            this._fileMonitor.cancel();
            this._fileMonitor = null;
        }
        if (this._indicator) {
            this._indicator.destroy();
            this._indicator = null;
        }
        this._icon = null;
    }

    _startMonitoring() {
        try {
            GLib.mkdir_with_parents(this._dataDir, 0o755);
            const dirFile = Gio.File.new_for_path(this._dataDir);
            this._fileMonitor = dirFile.monitor_directory(Gio.FileMonitorFlags.NONE, null);
            this._fileMonitor.connect('changed', (_monitor, file) => {
                if (file && file.get_basename() !== 'widget.json')
                    return;
                if (this._debounceId)
                    GLib.source_remove(this._debounceId);
                this._debounceId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 150, () => {
                    this._debounceId = 0;
                    this._refresh();
                    return GLib.SOURCE_REMOVE;
                });
            });
        } catch (e) {
            console.error('[beike-next] Failed to watch data dir:', e);
        }
    }

    _readWidgetData() {
        try {
            const file = Gio.File.new_for_path(this._dataPath);
            if (!file.query_exists(null))
                return null;
            const [ok, bytes] = file.load_contents(null);
            if (!ok)
                return null;
            const text = new TextDecoder('utf-8').decode(bytes);
            return JSON.parse(text);
        } catch (e) {
            console.error('[beike-next] Failed to parse widget.json:', e);
            return null;
        }
    }

    _refresh() {
        if (!this._indicator)
            return;

        const data = this._readWidgetData();
        const menu = this._indicator.menu;
        menu.removeAll();

        const now = new Date();
        const todayYear = now.getFullYear();
        const todayMonth = now.getMonth() + 1;
        const todayDay = now.getDate();
        const weekday = toMondayWeekday(now.getDay());
        const nowMinute = now.getHours() * 60 + now.getMinutes();

        if (!data) {
            this._addMessageItem(menu, '请先打开 Beike NEXT 登录同步课表');
            this._addLaunchItem(menu);
            return;
        }

        if (!data.hasData) {
            this._addMessageItem(menu, '课表未加载');
            this._addLaunchItem(menu);
            return;
        }

        if (data.holidayMode) {
            this._addMessageItem(menu, '假期愉快，要天天开心呀～');
            this._addLaunchItem(menu);
            return;
        }

        if (data.examMode) {
            if (data.examName) {
                this._addMessageItem(menu, `${data.examLabel ?? '考试'}: ${data.examName}`);
                if (data.examDate || data.examTime)
                    this._addMessageItem(menu, `${data.examDate ?? ''} ${data.examTime ?? ''}`.trim());
                if (data.examRoom)
                    this._addMessageItem(menu, `考场: ${data.examRoom}`);
            } else {
                this._addMessageItem(menu, '近期暂无待考科目');
            }
            this._addLaunchItem(menu);
            return;
        }

        const calendarDays = data.calendarDays;
        if (weekday <= 5 && isCalendarRestDay(calendarDays, todayYear, todayMonth, todayDay)) {
            this._addMessageItem(menu, '今天校历标注为调休放假');
            this._addLaunchItem(menu);
            return;
        }

        const termSeason = data.termSeason ?? 1;
        const isSummerTerm = termSeason >= 3;
        const allClasses = data.allClasses ?? [];
        const allPeriods = data.allPeriods ?? [];
        const maxWeek = getMaxWeekIndex(allClasses, calendarDays);

        let todayWeekIndex = null;
        if (isSummerTerm && (data.summerTermStartYear ?? -1) >= 0) {
            todayWeekIndex = computeSummerWeekIndex(
                data.summerTermStartYear,
                data.summerTermStartMonth,
                data.summerTermStartDay,
                now
            );
        } else {
            todayWeekIndex = getWeekIndexForDate(
                calendarDays,
                maxWeek,
                todayYear,
                todayMonth,
                todayDay
            );
        }

        if (todayWeekIndex === null) {
            this._addMessageItem(menu, '校历数据未就绪');
            this._addLaunchItem(menu);
            return;
        }

        const header = new PopupMenu.PopupMenuItem(
            `${todayMonth}月${todayDay}日 第${todayWeekIndex}周`,
            {reactive: false}
        );
        header.label.add_style_class_name('beike-menu-header');
        menu.addMenuItem(header);

        const todayRaw = allClasses.filter(
            cls => cls.day === weekday && Array.isArray(cls.weeks) && cls.weeks.includes(todayWeekIndex)
        );
        const todayClasses = buildResolvedClasses(todayRaw, allPeriods);

        if (todayClasses.length === 0) {
            menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
            const msg = weekday >= 6 ? '周末愉快～' : '今天一节课都没有';
            this._addMessageItem(menu, msg);
            this._addLaunchItem(menu);
            return;
        }

        const ongoing = todayClasses.filter(
            c => nowMinute >= c.startMinute && nowMinute < c.endMinute
        );
        const upcoming = todayClasses.filter(c => c.startMinute > nowMinute);

        let summaryText;
        if (ongoing.length > 0) {
            const target = ongoing[0];
            const loc = target.locationName ? ` ${target.locationName}` : '';
            summaryText = ongoing.length > 1
                ? `上课中 课程冲突 (${ongoing.length}门)`
                : `上课中 ${target.className} ${formatTime(target.startMinute)}-${formatTime(target.endMinute)}${loc}`;
        } else if (upcoming.length > 0) {
            const firstStart = upcoming[0].startMinute;
            const sameStart = upcoming.filter(c => c.startMinute === firstStart);
            const target = sameStart[0];
            const loc = target.locationName ? ` ${target.locationName}` : '';
            summaryText = sameStart.length > 1
                ? `下一节 课程冲突 ${formatTime(target.startMinute)}`
                : `下一节 ${target.className} ${formatTime(target.startMinute)}${loc}`;
        } else {
            summaryText = '今天的课都上完啦～';
        }
        this._addMessageItem(menu, summaryText);
        menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());

        for (const cls of todayClasses) {
            const isOngoing = nowMinute >= cls.startMinute && nowMinute < cls.endMinute;
            const item = new PopupMenu.PopupBaseMenuItem({reactive: false});
            const box = new St.BoxLayout({
                vertical: false,
                style_class: 'beike-course-row',
                x_expand: true,
            });
            const timeLabel = new St.Label({
                text: `${formatTime(cls.startMinute)}-${formatTime(cls.endMinute)}`,
                style_class: 'beike-course-time',
                y_align: Clutter.ActorAlign.CENTER,
            });
            const infoBox = new St.BoxLayout({vertical: true, x_expand: true});
            const nameLabel = new St.Label({
                text: isOngoing ? `● ${cls.className}` : cls.className,
                style_class: isOngoing ? 'beike-course-ongoing' : 'beike-course-name',
            });
            infoBox.add_child(nameLabel);
            const metaParts = [cls.locationName, cls.teacherName].filter(Boolean);
            if (metaParts.length > 0) {
                infoBox.add_child(new St.Label({
                    text: metaParts.join(' '),
                    style_class: 'beike-course-meta',
                }));
            }
            box.add_child(timeLabel);
            box.add_child(infoBox);
            item.add_child(box);
            menu.addMenuItem(item);
        }

        this._addLaunchItem(menu);
    }

    _addMessageItem(menu, text) {
        const item = new PopupMenu.PopupMenuItem(text, {reactive: false});
        item.label.add_style_class_name('beike-menu-empty');
        menu.addMenuItem(item);
    }

    _addLaunchItem(menu) {
        menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        const launchItem = new PopupMenu.PopupMenuItem('打开 Beike NEXT');
        launchItem.connect('activate', () => {
            try {
                GLib.spawn_command_line_async('beike_next');
            } catch (e) {
                console.error('[beike-next] Failed to launch app:', e);
            }
        });
        menu.addMenuItem(launchItem);
    }
}
