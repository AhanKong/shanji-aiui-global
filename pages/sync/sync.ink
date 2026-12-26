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

    if (state === 'idle' || state === 'error') {
      // Same direction contract as PitchHUD: forward (Down/Right) = next,
      // Up/Down adjust digit, Left/Right move cursor slot.
      if (code === 'ArrowUp') {
        if (this.dedupeDirection()) return;
        this.setData({ syncState: 'idle', errorMsg: '' });
        this.adjustDigit(1);
      } else if (code === 'ArrowDown') {
        if (this.dedupeDirection()) return;
        this.setData({ syncState: 'idle', errorMsg: '' });
        this.adjustDigit(-1);
      } else if (code === 'ArrowLeft') {
        if (this.dedupeDirection()) return;
        this.setData({ syncState: 'idle', errorMsg: '', cursor: Math.max(0, this.data.cursor - 1) });
      } else if (code === 'ArrowRight') {
        if (this.dedupeDirection()) return;
        this.setData({ syncState: 'idle', errorMsg: '', cursor: Math.min(3, this.data.cursor + 1) });
      } else if (code === 'Enter') {
        if (state === 'error') this.startSync();
        else this.advanceCursor();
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
    this._syncAttempt(0);
  },
  // Same transport as PitchHUD: fetch() against the relay deck endpoint.
  // wx.request fails in the simulator without a statusCode, which used to
  // surface as a misleading "network unavailable" even for a wrong code
  // (relay itself returns HTTP 404 DECK_NOT_FOUND, curl-verified).
  _syncAttempt(attempt) {
    this.setData({ syncState: 'syncing', errorMsg: attempt ? '网络不稳，自动重试中…' : '' });
    const codeStr = this.data.code.join('');
    const startTime = Date.now();
    this.abortController = (typeof AbortController !== 'undefined') ? new AbortController() : null;
    if (this.syncTimer) clearTimeout(this.syncTimer);
    this.syncTimer = setTimeout(() => {
      if (this.abortController) { try { this.abortController.abort(); } catch (e) {} }
    }, SYNC_TIMEOUT_MS);

    const self = this;
    let request;
    if (typeof fetch === 'function') {
      const opts = { method: 'GET' };
      if (this.abortController) opts.signal = this.abortController.signal;
      request = fetch(SYNC_URL + codeStr, opts).then((res) => {
        if (!(res.status >= 200 && res.status < 300)) {
          const httpErr = new Error('HTTP ' + res.status);
          httpErr.statusCode = res.status;
          throw httpErr;
        }
        return res.json();
      });
    } else {
      request = new Promise((resolve, reject) => {
        wx.request({ url: SYNC_URL + codeStr, method: 'GET', timeout: SYNC_TIMEOUT_MS,
          success: (res) => {
            if (!(res.statusCode >= 200 && res.statusCode < 300)) {
              const httpErr = new Error('HTTP ' + res.statusCode);
              httpErr.statusCode = res.statusCode;
              reject(httpErr);
            } else {
              try { resolve(typeof res.data === 'string' ? JSON.parse(res.data) : res.data); }
              catch (e) { reject(e); }
            }
          },
          fail: reject });
      });
    }
    request
      .then((data) => {
        if (self.syncTimer) { clearTimeout(self.syncTimer); self.syncTimer = null; }
        const incomingCards = (data && Array.isArray(data.cards)) ? data.cards : [];
        const result = importCards(incomingCards);
        const statsText = '新增' + result.added + ' 更新' + result.updated + ' 淘汰' + result.evicted + ' 共' + result.total + '张';
        self.setData({ syncState: 'success', syncedCount: result.total, syncStats: statsText });
      })
      .catch((err) => {
        if (self.syncTimer) { clearTimeout(self.syncTimer); self.syncTimer = null; }
        const elapsed = Date.now() - startTime;
        const status = err && err.statusCode;
        // Wrong/expired code: relay 404/410, never retry, never call it network.
        if (status === 404) { self.setData({ syncState: 'error', errorMsg: '同步码无效或已过期，请核对4位码后重试' }); return; }
        if (status === 410) { self.setData({ syncState: 'error', errorMsg: '同步码已失效，请在手机上重新生成' }); return; }
        if (status === 409) { self.setData({ syncState: 'error', errorMsg: '卡包校验失败，请在手机上重新生成同步码' }); return; }
        if (status === 429) { self.setData({ syncState: 'error', errorMsg: '尝试太频繁，请稍后再试' }); return; }
        const timedOut = (err && err.name === 'AbortError' && elapsed >= SYNC_TIMEOUT_MS - 50)
          || /timeout/i.test(String((err && (err.message || err.errMsg)) || ''));
        const cancelled = err && err.name === 'AbortError' && !timedOut;
        if (cancelled) { self.setData({ syncState: 'error', errorMsg: '同步已取消' }); return; }
        // Network/timeout/5xx: retry once like PitchHUD before giving up.
        if ((!status || status >= 500) && attempt < 1) { self._syncAttempt(attempt + 1); return; }
        let msg;
        if (timedOut) msg = '同步超时，请检查网络后重试';
        else if (status >= 500) msg = '同步服务繁忙，请稍后重试';
        else if (status) msg = '同步失败（' + status + '），请核对同步码后重试';
        else msg = '网络不可用，请检查网络后重试';
        self.setData({ syncState: 'error', errorMsg: msg });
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
  onSlotTap(event) {
    const idx = event.currentTarget.dataset.index;
    if (typeof idx !== 'number') return;
    this.setData({ syncState: 'idle', errorMsg: '', cursor: idx });
    this.adjustDigit(1);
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

    <view ink:if="{{syncState === 'idle'}}" class="steps-area">
      <text class="step-text">①手机打开 shanji-relay.pages.dev</text>
      <text class="step-text">②在手机上生成4位同步码</text>
      <text class="step-text">③在眼镜输入下方4位码</text>
    </view>
    <view class="gap-sm"></view>
    <view ink:if="{{syncState === 'idle'}}" class="code-area">
      <view class="code-row">
        <view class="code-slot {{cursor === 0 ? 'slot-active' : ''}}" bindtap="onSlotTap" data-index="0">
          <text class="code-digit {{cursor === 0 ? 'digit-active' : 'digit-inactive'}}">{{code[0]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 1 ? 'slot-active' : ''}}" bindtap="onSlotTap" data-index="1">
          <text class="code-digit {{cursor === 1 ? 'digit-active' : 'digit-inactive'}}">{{code[1]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 2 ? 'slot-active' : ''}}" bindtap="onSlotTap" data-index="2">
          <text class="code-digit {{cursor === 2 ? 'digit-active' : 'digit-inactive'}}">{{code[2]}}</text>
        </view>
        <view class="code-gap"></view>
        <view class="code-slot {{cursor === 3 ? 'slot-active' : ''}}" bindtap="onSlotTap" data-index="3">
          <text class="code-digit {{cursor === 3 ? 'digit-active' : 'digit-inactive'}}">{{code[3]}}</text>
        </view>
      </view>
      <view class="gap-sm"></view>
      <text class="hint-text">上下滑动调数字 · 向前下一位 · 单击确认</text>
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

.steps-area {
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
  flex-shrink: 0;
}

.step-text {
  font-size: 11px;
  line-height: 16px;
  color: rgba(0,255,102,0.72);
  text-align: center;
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
