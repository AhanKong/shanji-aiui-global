<script def>
{
  "navigationBarTitleText": "闪记 Shanji"
}
</script>

<script setup>
import wx from 'wx';
import { getTodayStats } from '../../core/scheduler.js';
import { PHANTOM_WINDOW_MS, HISTORY_KEY } from '../../config/config.js';
import { loadHistory, summarize } from '../../core/history.js';

const ENTRIES = [
  { label: '说出来复习', mode: 'normal' },
  { label: '考前冲刺', mode: 'exam' },
  { label: '盲抽冲刺·弱卡', mode: 'blind' },
  { label: '同步卡包', mode: null },
];

export default {
  data: {
    selectedIndex: 0,
    todayDue: 0,
    reviewedToday: 0,
    totalToday: 0,
    progressPct: 0,
    historyLine: '',
    todayLine: '',
    hint: '',
  },
  onLoad() {
    this.refreshStats();
  },
  onShow() {
    this.refreshStats();
    // Simulator hosts may not re-fire onShow after navigateBack; poll
    // while home is visible so judged cards visibly deduct from due.
    if (this.statsTimer) clearInterval(this.statsTimer);
    this.statsTimer = setInterval(() => this.refreshStats(), 1000);
  },
  onHide() {
    if (this.statsTimer) { clearInterval(this.statsTimer); this.statsTimer = null; }
  },
  onUnload() {
    if (this.statsTimer) { clearInterval(this.statsTimer); this.statsTimer = null; }
    if (this.hintTimer) {
      clearTimeout(this.hintTimer);
      this.hintTimer = null;
    }
  },
  onKeyDown(event) {
    const code = event.code;
    if (code === 'ArrowUp' || code === 'ArrowLeft') {
      if (this.dedupeDirection(code)) return;
      this.moveSelection(-1);
    } else if (code === 'ArrowDown' || code === 'ArrowRight') {
      if (this.dedupeDirection(code)) return;
      this.moveSelection(1);
    } else if (code === 'Enter') {
      this.activateEntry();
    }
  },
  onKeyUp(event) {
    // Root page: do not intercept Backspace — host default exits agent
  },
  moveSelection(delta) {
    const cur = this.data.selectedIndex;
    const next = cur + delta;
    if (next < 0) {
      this.showHint('已是第一项');
      return;
    }
    if (next > ENTRIES.length - 1) {
      this.showHint('已是最后一项');
      return;
    }
    this.setData({ selectedIndex: next });
  },
  activateEntry() {
    const idx = this.data.selectedIndex;
    const entry = ENTRIES[idx];
    if (!entry) return;
    if (entry.mode !== null) {
      wx.navigateTo({ url: '/pages/review/review?mode=' + entry.mode });
    } else {
      wx.navigateTo({ url: '/pages/sync/sync' });
    }
  },
  onEntryTap(event) {
    const idx = event.currentTarget.dataset.index;
    if (typeof idx !== 'number') return;
    this.setData({ selectedIndex: idx });
    const entry = ENTRIES[idx];
    if (!entry) return;
    if (entry.mode !== null) {
      wx.navigateTo({ url: '/pages/review/review?mode=' + entry.mode });
    } else {
      wx.navigateTo({ url: '/pages/sync/sync' });
    }
  },
  refreshStats() {
    const now = Date.now();
    const stats = getTodayStats(now);
    const pct = stats.totalToday > 0
      ? Math.round((stats.reviewedToday / stats.totalToday) * 100)
      : 0;
    const hist = summarize(loadHistory(wx, HISTORY_KEY), now);
    let historyLine = '';
    if (hist.total > 0) {
      historyLine = '连续' + hist.streakDays + '天 · 近7天' + hist.last7Count + '次';
      if (hist.recallRate7d !== null) {
        historyLine += ' · 记住' + Math.round(hist.recallRate7d * 100) + '%';
      }
    }
    let todayLine = '';
    if (hist.todayCount > 0) {
      todayLine = '今日已复习' + hist.todayCount + '张';
      if (hist.todayRecallRate !== null) {
        todayLine += ' · 正确率' + Math.round(hist.todayRecallRate * 100) + '%';
      }
    }
    this.setData({
      todayLine: todayLine,
      todayDue: stats.dueCount,
      reviewedToday: stats.reviewedToday,
      totalToday: stats.totalToday,
      progressPct: pct,
      historyLine: historyLine,
    });
  },
  showHint(text) {
    if (this.hintTimer) {
      clearTimeout(this.hintTimer);
      this.hintTimer = null;
    }
    this.setData({ hint: text });
    this.hintTimer = setTimeout(() => {
      this.setData({ hint: '' });
      this.hintTimer = null;
    }, 3000);
  },
  dedupeDirection(code) {
    const now = Date.now();
    if (this._lastDirTime && (now - this._lastDirTime) < 1200) {
      return true;
    }
    this._lastDirTime = now;
    return false;
  },
};
</script>

<page>
  <view class="page-root">
    <view class="top-space"></view>
    <view class="title-area">
      <text class="title">闪记</text>
      <text class="slogan">说出来，才算记住</text>
    </view>
    <view class="gap-sm"></view>
    <view class="stats-area">
      <text class="due-number">{{todayDue}}</text>
      <text class="due-label">张待复习</text>
    </view>
    <view ink:if="{{historyLine}}" class="history-area">
      <text class="history-text">{{historyLine}}</text>
    </view>
    <view ink:if="{{todayLine}}" class="history-area">
      <text class="history-text">{{todayLine}}</text>
    </view>
    <view class="progress-area">
      <view class="progress-track">
        <view class="progress-fill" style="width: {{progressPct}}%;"></view>
      </view>
    </view>
    <view class="gap-md"></view>
    <view class="entry-list">
      <view class="entry-btn {{selectedIndex === 0 ? 'entry-selected' : ''}}" bindtap="onEntryTap" data-index="0">
        <text class="entry-label">说出来复习</text>
        <view class="entry-marker">
          <view ink:if="{{selectedIndex === 0}}" class="entry-dot"></view>
        </view>
      </view>
      <view class="gap-xs"></view>
      <view class="entry-btn {{selectedIndex === 1 ? 'entry-selected' : ''}}" bindtap="onEntryTap" data-index="1">
        <text class="entry-label">考前冲刺</text>
        <view class="entry-marker">
          <view ink:if="{{selectedIndex === 1}}" class="entry-dot"></view>
        </view>
      </view>
      <view class="gap-xs"></view>
      <view class="entry-btn {{selectedIndex === 2 ? 'entry-selected' : ''}}" bindtap="onEntryTap" data-index="2">
        <text class="entry-label">盲抽冲刺·弱卡</text>
        <view class="entry-marker">
          <view ink:if="{{selectedIndex === 2}}" class="entry-dot"></view>
        </view>
      </view>
      <view class="gap-xs"></view>
      <view class="entry-btn {{selectedIndex === 3 ? 'entry-selected' : ''}}" bindtap="onEntryTap" data-index="3">
        <text class="entry-label">同步卡包</text>
        <view class="entry-marker">
          <view ink:if="{{selectedIndex === 3}}" class="entry-dot"></view>
        </view>
      </view>
    </view>
    <view class="bottom-space"></view>
    <view class="footer-area">
      <text class="footer-text">先开口说答案 · 向前滑动下一项</text>
    </view>
    <view ink:if="{{hint}}" class="hint-bar">
      <text class="hint-text">{{hint}}</text>
    </view>
  </view>
</page>

<style>
.page-root {
  display: flex;
  flex-direction: column;
  width: 100%;
  height: 100%;
  padding: 12px 16px;
  box-sizing: border-box;
  background-color: #000000;
}

.top-space {
  height: 20px;
  flex-shrink: 0;
}

.title-area {
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
  height: 40px;
  flex-shrink: 0;
}

.slogan {
  font-size: 10px;
  line-height: 14px;
  color: rgba(0,255,102,0.48);
}

.title {
  font-size: 16px;
  font-weight: 500;
  line-height: 22px;
  color: #00FF66;
}

.gap-sm {
  height: 8px;
  flex-shrink: 0;
}

.stats-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: baseline;
  height: 36px;
  flex-shrink: 0;
}

.due-number {
  font-size: 13px;
  font-weight: 500;
  font-family: monospace;
  line-height: 18px;
  color: #00FF66;
}

.due-label {
  font-size: 10px;
  font-weight: 400;
  line-height: 14px;
  color: rgba(0,255,102,0.48);
  margin-left: 4px;
}

.history-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 14px;
  flex-shrink: 0;
}

.history-text {
  font-size: 10px;
  font-weight: 400;
  line-height: 14px;
  color: rgba(0,255,102,0.48);
}

.progress-area {
  display: flex;
  flex-direction: row;
  align-items: center;
  height: 12px;
  flex-shrink: 0;
}

.progress-track {
  width: 100%;
  height: 1px;
  background-color: rgba(0,255,102,0.24);
}

.progress-fill {
  height: 1px;
  background-color: rgba(0,255,102,0.72);
}

.gap-md {
  height: 8px;
  flex-shrink: 0;
}

.entry-list {
  display: flex;
  flex-direction: column;
  flex-shrink: 0;
}

.entry-btn {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 40px;
  border: 1px solid rgba(0,255,102,0.48);
  border-radius: 4px;
  background-color: transparent;
  flex-shrink: 0;
}

.entry-selected {
  border: 2px solid rgba(0,255,102,0.72);
  background-color: rgba(0,255,102,0.12);
}

.entry-label {
  font-size: 11px;
  font-weight: 500;
  line-height: 15px;
  color: rgba(0,255,102,0.72);
}

.entry-selected .entry-label {
  color: #00FF66;
}

.entry-marker {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  width: 8px;
  margin-left: 4px;
}

.entry-dot {
  width: 4px;
  height: 4px;
  border-radius: 9999px;
  background-color: #00FF66;
}

.gap-xs {
  height: 4px;
  flex-shrink: 0;
}

.bottom-space {
  flex: 1 1 auto;
  min-height: 0;
}

.footer-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 16px;
  flex-shrink: 0;
}

.footer-text {
  font-size: 10px;
  line-height: 14px;
  color: rgba(0,255,102,0.48);
}

.hint-bar {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 18px;
  flex-shrink: 0;
}

.hint-text {
  font-size: 12px;
  font-weight: 400;
  line-height: 16px;
  color: rgba(0,255,102,0.48);
}
</style>
