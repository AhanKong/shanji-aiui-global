<script def>
{
  "navigationBarTitleText": "同步"
}
</script>

<script setup>
import wx from 'wx';
import { SYNC_URL, SYNC_TIMEOUT_MS, PHANTOM_WINDOW_MS } from '../../config/config.js';
import { importCards } from '../../core/scheduler.js';

export default {
  data: {
    code: [0, 0, 0, 0],
    cursor: 0,
    syncState: 'idle',
    errorMsg: '',
    syncedCount: 0,
    syncStats: '',
  },
  onLoad() {
    this.armedAt = Date.now();
    this.abortController = null;
    this.syncTimer = null;
  },
  onShow() {
    this.armedAt = Date.now();
  },
  onUnload() {
    this.cancelSync();
    if (this.syncTimer) {
      clearTimeout(this.syncTimer);
      this.syncTimer = null;
    }
  },
  onKeyDown(event) {
    if (this.isPhantom()) return;
    const code = event.code;
    const state = this.data.syncState;

    if (state === 'idle') {
      if (code === 'ArrowUp' || code === 'ArrowLeft') {
        if (this.dedupeDirection()) return;
        this.adjustDigit(1);
      } else if (code === 'ArrowDown' || code === 'ArrowRight') {
        if (this.dedupeDirection()) return;
        this.adjustDigit(-1);
      } else if (code === 'Enter') {
        this.advanceCursor();
      }
    } else if (state === 'error') {
      if (code === 'Enter') {
        this.startSync();
      }
    } else if (state === 'success') {
      if (code === 'Enter') {
        wx.navigateBack();
      }
    }
    // syncing: no key operations except Backspace (handled in onKeyUp)
  },
  onKeyUp(event) {
    if (this.isPhantom()) return;
    const code = event.code;
    if (code === 'Backspace') {
      event.preventDefault();
      const state = this.data.syncState;
      if (state === 'syncing') {
        this.cancelSync();
        wx.navigateBack();
      } else if (state === 'idle') {
        if (this.data.cursor > 0) {
          this.setData({ cursor: this.data.cursor - 1 });
        } else {
          wx.navigateBack();
        }
      } else {
        wx.navigateBack();
      }
    }
  },
  adjustDigit(delta) {
    const cur = this.data.cursor;
    const code = this.data.code.slice();
    let val = code[cur] + delta;
    if (val > 9) val = 0;
    if (val < 0) val = 9;
    code[cur] = val;
    this.setData({ code: code });
  },
  advanceCursor() {
    const cur = this.data.cursor;
    if (cur < 3) {
      this.setData({ cursor: cur + 1 });
    } else {
      this.startSync();
    }
  },
  startSync() {
    this.setData({ syncState: 'syncing', errorMsg: '' });
    this.abortController = new AbortController();
    const codeStr = this.data.code.join('');
    const startTime = Date.now();

    this.syncTimer = setTimeout(() => {
      if (this.abortController) {
        this.abortController.abort();
      }
    }, SYNC_TIMEOUT_MS);

    new Promise((resolve, reject) => { wx.request({ url: SYNC_URL + codeStr,
      method: 'GET',
      timeout: SYNC_TIMEOUT_MS, success: resolve, fail: reject,
    })
      }).then((res) => {
        if (!(res.statusCode >= 200 && res.statusCode < 300)) {
          throw new Error('HTTP ' + res.statusCode);
        }
        return typeof res.data === 'string' ? JSON.parse(res.data) : res.data;
      })
      .then((data) => {
        if (this.syncTimer) {
          clearTimeout(this.syncTimer);
          this.syncTimer = null;
        }
        // Import cards via fingerprint matching + 200-card limit enforcement
        const incomingCards = (data && Array.isArray(data.cards)) ? data.cards : [];
        const result = importCards(incomingCards);
        const statsText = '新增' + result.added + ' 更新' + result.updated + ' 淘汰' + result.evicted + ' 共' + result.total + '张';
        this.setData({
          syncState: 'success',
          syncedCount: result.total,
          syncStats: statsText,
        });
      })
      .catch((err) => {
        if (this.syncTimer) {
          clearTimeout(this.syncTimer);
          this.syncTimer = null;
        }
        const elapsed = Date.now() - startTime;
        let msg;
        if (err && err.name === 'AbortError' && elapsed >= SYNC_TIMEOUT_MS) {
          msg = '同步超时，请重试';
        } else if (err && err.name === 'AbortError') {
          msg = '同步已取消';
        } else {
          msg = '同步失败：' + ((err && (err.message || err.errMsg)) ? (err.message || err.errMsg) : '网络不可用') + '，请检查网络后重试';
        }
        this.setData({ syncState: 'error', errorMsg: msg });
      });
  },
  cancelSync() {
    if (this.abortController) {
      try {
        this.abortController.abort();
      } catch (e) {
        // ignore
      }
      this.abortController = null;
    }
    if (this.syncTimer) {
      clearTimeout(this.syncTimer);
      this.syncTimer = null;
    }
  },
  onRetryTap() {
    this.startSync();
  },
  onSuccessTap() {
    wx.navigateBack();
  },
  isPhantom() {
    if (!this.armedAt) return false;
    return (Date.now() - this.armedAt) < PHANTOM_WINDOW_MS;
  },
  dedupeDirection() {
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
      <text class="title">同步</text>
    </view>
    <view class="gap-sm"></view>

    <view ink:if="{{syncState === 'idle'}}" class="code-area">
      <view class="code-row">
        <view class="code-slot {{cursor === 0 ? 'slot-active' : ''}}">
          <text class="code-digit {{cursor === 0 ? 'digit-active' : 'digit-inactive'}}">{{code[0]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 1 ? 'slot-active' : ''}}">
          <text class="code-digit {{cursor === 1 ? 'digit-active' : 'digit-inactive'}}">{{code[1]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 2 ? 'slot-active' : ''}}">
          <text class="code-digit {{cursor === 2 ? 'digit-active' : 'digit-inactive'}}">{{code[2]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 3 ? 'slot-active' : ''}}">
          <text class="code-digit {{cursor === 3 ? 'digit-active' : 'digit-inactive'}}">{{code[3]}}</text>
        </view>
      </view>
      <view class="gap-sm"></view>
      <text class="hint-text">滑动调数字 · 单击确认</text>
    </view>

    <view ink:if="{{syncState === 'syncing'}}" class="code-area">
      <view class="code-row dim">
        <text class="code-digit digit-inactive">{{code[0]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[1]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[2]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[3]}}</text>
      </view>
      <view class="gap-sm"></view>
      <text class="status-text">同步中…</text>
      <view class="gap-xs"></view>
      <text class="hint-text">双击取消</text>
    </view>

    <view ink:if="{{syncState === 'success'}}" class="code-area">
      <text class="result-text">同步成功</text>
      <view class="gap-sm"></view>
      <text class="hint-text">{{syncStats}}</text>
    </view>

    <view ink:if="{{syncState === 'error'}}" class="code-area">
      <view class="error-box">
        <text class="error-text">{{errorMsg}}</text>
      </view>
      <view class="gap-sm"></view>
      <view class="code-row dim">
        <text class="code-digit digit-inactive">{{code[0]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[1]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[2]}}</text>
        <view class="code-gap"></view>
        <text class="code-digit digit-inactive">{{code[3]}}</text>
      </view>
    </view>

    <view class="flex-spacer"></view>

    <view class="status-area">
      <view ink:if="{{syncState === 'idle'}}" class="action-btn action-btn-selected" bindtap="onRetryTap">
        <text class="action-label action-label-active">开始同步</text>
      </view>
      <view ink:if="{{syncState === 'error'}}" class="action-btn action-btn-selected" bindtap="onRetryTap">
        <text class="action-label action-label-active">重试</text>
      </view>
      <view ink:if="{{syncState === 'success'}}" class="action-btn action-btn-selected" bindtap="onSuccessTap">
        <text class="action-label action-label-active">返回</text>
      </view>
    </view>
    <view class="bottom-space"></view>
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
  height: 36px;
  flex-shrink: 0;
}

.title-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 24px;
  flex-shrink: 0;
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

.code-area {
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
}

.code-row {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 40px;
  flex-shrink: 0;
}

.code-row.dim {
  opacity: 1;
}

.code-slot {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  width: 32px;
  height: 36px;
  border: 1px solid rgba(0,255,102,0.48);
  border-radius: 4px;
  background-color: transparent;
}

.slot-active {
  border: 2px solid rgba(0,255,102,0.72);
  background-color: rgba(0,255,102,0.12);
}

.code-gap {
  width: 8px;
  flex-shrink: 0;
}

.code-digit {
  font-size: 13px;
  font-weight: 500;
  font-family: monospace;
  line-height: 18px;
}

.digit-active {
  color: #00FF66;
}

.digit-inactive {
  color: rgba(0,255,102,0.48);
}

.hint-text {
  font-size: 12px;
  font-weight: 400;
  line-height: 16px;
  color: rgba(0,255,102,0.48);
  text-align: center;
}

.status-text {
  font-size: 12px;
  font-weight: 400;
  line-height: 16px;
  color: rgba(0,255,102,0.72);
  text-align: center;
}

.result-text {
  font-size: 14px;
  font-weight: 400;
  line-height: 20px;
  color: #00FF66;
  text-align: center;
}

.error-box {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  padding: 8px 12px;
  border: 1px dashed rgba(0,255,102,0.72);
  border-radius: 4px;
  background-color: rgba(0,255,102,0.06);
}

.error-text {
  font-size: 12px;
  font-weight: 400;
  line-height: 16px;
  color: rgba(0,255,102,0.48);
  text-align: center;
}

.gap-xs {
  height: 4px;
  flex-shrink: 0;
}

.flex-spacer {
  flex: 1 1 auto;
  min-height: 0;
}

.status-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 36px;
  flex-shrink: 0;
}

.action-btn {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  min-height: 32px;
  height: 32px;
  padding: 0 16px;
  border: 1px solid rgba(0,255,102,0.48);
  border-radius: 4px;
  background-color: transparent;
}

.action-btn-selected {
  border: 2px solid rgba(0,255,102,0.72);
  background-color: rgba(0,255,102,0.12);
}

.action-label {
  font-size: 11px;
  font-weight: 500;
  line-height: 15px;
  color: rgba(0,255,102,0.72);
}

.action-label-active {
  color: #00FF66;
}

.bottom-space {
  height: 24px;
  flex-shrink: 0;
}
</style>
