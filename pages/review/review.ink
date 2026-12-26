<script def>
{
  "navigationBarTitleText": "复习"
}
</script>

<script setup>
import wx from 'wx';
import { getDueCards, getExamCards, getCard, gradeAndUpdate } from '../../core/scheduler.js';
import { RATING_LABELS, RATINGS, PHANTOM_WINDOW_MS, DIRECTION_ALIAS_DEDUPE_MS, HISTORY_KEY } from '../../config/config.js';
import { recordReview, undoReview } from '../../core/history.js';
import { truncateVisual } from '../../core/text.js';

const CATEGORY_LABELS = {
  math: '高数',
  cet: '四六级',
  cs: '计算机',
  imported: '导入',
};

const MAX_UNDO = 3;

export default {
  data: {
    phase: 'front',
    cardIndex: 0,
    total: 0,
    card: null,
    categoryLabel: '',
    frontText: '',
    backText: '',
    trapText: '',
    trapVisible: false,
    selectedRating: 1,
    hint: '',
    modeLabel: '普通复习',
  },
  onLoad(query) {
    const mode = (query && query.mode) || 'normal';
    this.examMode = mode === 'exam';
    this.undoStack = [];
    this.reviewed = 0;
    this.againCount = 0;
    const now = Date.now();
    const ids = this.examMode ? getExamCards() : getDueCards(now);
    this.queue = ids;
    if (ids.length === 0) {
      this.setData({ phase: 'done', total: 0, cardIndex: 0 });
      return;
    }
    const firstCard = getCard(ids[0]);
    const prepared = this.prepareCard(firstCard);
    this.setData({
      phase: 'front',
      cardIndex: 0,
      total: ids.length,
      card: firstCard,
      categoryLabel: firstCard ? (CATEGORY_LABELS[firstCard.category] || '') : '',
      frontText: prepared.frontText,
      backText: prepared.backText,
      trapText: prepared.trapText,
      trapVisible: prepared.trapVisible,
      selectedRating: 1,
      hint: '',
      modeLabel: this.examMode ? '考前模式' : '普通复习',
    });
    this.armedAt = Date.now();
  },
  onShow() {
    this.armedAt = Date.now();
  },
  onUnload() {
    if (this.hintTimer) {
      clearTimeout(this.hintTimer);
      this.hintTimer = null;
    }
  },
  onKeyDown(event) {
    if (this.isPhantom()) return;
    const code = event.code;
    const phase = this.data.phase;

    if (phase === 'front') {
      if (code === 'Enter') {
        this.setData({ phase: 'back', selectedRating: 1 });
      }
    } else if (phase === 'back') {
      if (code === 'ArrowUp' || code === 'ArrowLeft') {
        if (this.dedupeDirection()) return;
        this.moveRating(-1);
      } else if (code === 'ArrowDown' || code === 'ArrowRight') {
        if (this.dedupeDirection()) return;
        this.moveRating(1);
      } else if (code === 'Enter') {
        this.confirmRating();
      }
    } else if (phase === 'done') {
      if (code === 'Enter') {
        wx.navigateBack();
      }
    }
  },
  onKeyUp(event) {
    if (this.isPhantom()) return;
    const code = event.code;
    if (code === 'Backspace') {
      // Undo takes priority over navigateBack
      if (this.undoStack && this.undoStack.length > 0) {
        event.preventDefault();
        this.performUndo();
        return;
      }
      // Stack empty: default return behavior
      event.preventDefault();
      wx.navigateBack();
    }
  },
  onRatingTap(event) {
    const idx = event.currentTarget.dataset.index;
    if (typeof idx !== 'number') return;
    this.setData({ selectedRating: idx });
    this.confirmRating();
  },
  prepareCard(card) {
    if (!card) {
      return { frontText: '', backText: '', trapText: '', trapVisible: false };
    }
    var front = card.front != null ? card.front : (card.question != null ? card.question : '');
    var back = card.back != null ? card.back : (card.answer != null ? card.answer : '');
    var trap = card.trap != null ? card.trap : '';
    return {
      frontText: truncateVisual(front, 52),
      backText: truncateVisual(back, 24),
      trapText: truncateVisual(trap, 28),
      trapVisible: !!trap,
    };
  },
  pushUndo(cardId, prevProgress) {
    if (!this.undoStack) this.undoStack = [];
    var snapshot = {
      cardId: cardId,
      prevProgress: prevProgress || null,
      queue: this.queue.slice(),
      currentIndex: this.data.cardIndex,
      reviewed: this.reviewed,
      againCount: this.againCount,
    };
    this.undoStack.push(snapshot);
    if (this.undoStack.length > MAX_UNDO) {
      this.undoStack.shift();
    }
  },
  performUndo() {
    if (!this.undoStack || this.undoStack.length === 0) return;
    var snapshot = this.undoStack.pop();

    // Restore progress state
    var state = null;
    try {
      var raw = wx.getStorageSync('shanji_cards');
      if (raw && typeof raw === 'object') state = raw;
    } catch (e) {}
    if (!state) state = {};

    if (snapshot.prevProgress) {
      state[snapshot.cardId] = snapshot.prevProgress;
    } else {
      delete state[snapshot.cardId];
    }
    try { wx.setStorageSync('shanji_cards', state); } catch (e) {}
    undoReview(wx, HISTORY_KEY, snapshot.cardId);

    // Restore queue, index, counts
    this.queue = snapshot.queue;
    this.reviewed = snapshot.reviewed;
    this.againCount = snapshot.againCount;

    // Use snapshot.currentIndex directly as cardIndex.
    // Do NOT search for cardId's first occurrence — again reinsertion can
    // duplicate the cardId at a later position, causing a jump to wrong index.
    var idx = snapshot.currentIndex;
    if (idx < 0 || idx >= this.queue.length) idx = 0;
    var cardId = this.queue[idx];

    var card = getCard(cardId);
    var prepared = this.prepareCard(card);
    this.setData({
      phase: 'front',
      cardIndex: idx,
      total: this.queue.length,
      card: card,
      categoryLabel: card ? (CATEGORY_LABELS[card.category] || '') : '',
      frontText: prepared.frontText,
      backText: prepared.backText,
      trapText: prepared.trapText,
      trapVisible: prepared.trapVisible,
      selectedRating: 1,
      hint: '已撤回',
      done: false,
    });

    // Auto-clear hint after delay
    if (this.hintTimer) {
      clearTimeout(this.hintTimer);
      this.hintTimer = null;
    }
    this.hintTimer = setTimeout(() => {
      this.setData({ hint: '' });
      this.hintTimer = null;
    }, 3000);
  },
  moveRating(delta) {
    const cur = this.data.selectedRating;
    const next = cur + delta;
    if (next < 0) {
      this.showHint('已是第一档');
      return;
    }
    if (next > 2) {
      this.showHint('已是最后一档');
      return;
    }
    this.setData({ selectedRating: next });
  },
  confirmRating() {
    const idx = this.data.cardIndex;
    const rating = RATINGS[this.data.selectedRating];
    const cardId = this.queue[idx];
    if (!cardId) return;

    // Save undo snapshot before grading
    var state = null;
    try {
      var raw = wx.getStorageSync('shanji_cards');
      if (raw && typeof raw === 'object') state = raw;
    } catch (e) {}
    if (!state) state = {};
    this.pushUndo(cardId, state[cardId] || null);

    // Grade with examMode
    const result = gradeAndUpdate(cardId, rating, this.examMode);
    recordReview(wx, HISTORY_KEY, { cardId: cardId, rating: rating, at: Date.now(), exam: !!this.examMode });
    this.reviewed++;

    // Handle "again" reinsertion: insert at queue[idx+3]
    // idx = current card index; insert position is literally idx+3
    // Queue too short (< idx+4 elements) → append at tail
    // Don't insert duplicate if card already later in queue
    if (rating === 'again') {
      this.againCount++;
      var insertPos = idx + 3;
      var alreadyLater = false;
      for (var i = idx + 1; i < this.queue.length; i++) {
        if (this.queue[i] === cardId) { alreadyLater = true; break; }
      }
      if (!alreadyLater) {
        if (insertPos >= this.queue.length) {
          this.queue.push(cardId);
        } else {
          this.queue.splice(insertPos, 0, cardId);
        }
      }
    }

    // Label it as the NEXT review time so it is not read as this card's interval
    this.showHint('下次复习：' + result.hint);

    // Move to next card
    const nextIdx = idx + 1;
    if (nextIdx >= this.queue.length) {
      this.setData({ phase: 'done', total: this.queue.length, hint: '下次复习：' + result.hint });
      return;
    }
    const nextCard = getCard(this.queue[nextIdx]);
    const prepared = this.prepareCard(nextCard);
    this.setData({
      phase: 'front',
      cardIndex: nextIdx,
      total: this.queue.length,
      card: nextCard,
      categoryLabel: nextCard ? (CATEGORY_LABELS[nextCard.category] || '') : '',
      frontText: prepared.frontText,
      backText: prepared.backText,
      trapText: prepared.trapText,
      trapVisible: prepared.trapVisible,
      selectedRating: 1,
    });
  },
  isPhantom() {
    if (!this.armedAt) return false;
    return (Date.now() - this.armedAt) < PHANTOM_WINDOW_MS;
  },
  dedupeDirection() {
    const now = Date.now();
    if (this._lastDirTime && (now - this._lastDirTime) < DIRECTION_ALIAS_DEDUPE_MS) {
      return true;
    }
    this._lastDirTime = now;
    return false;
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
};
</script>

<page>
  <view class="page-root">
    <view class="top-space"></view>
    <view class="status-area">
      <text class="progress-text">{{cardIndex + 1}}/{{total}}</text>
      <view class="gap-status"></view>
      <text class="category-chip">{{modeLabel}}</text>
      <view class="gap-status"></view>
      <text class="category-chip">{{categoryLabel}}</text>
    </view>
    <view class="gap-sm"></view>

    <view ink:if="{{phase === 'front'}}" class="card-area">
      <view class="card-content">
        <text class="card-text card-text-front">{{frontText}}</text>
      </view>
      <view class="flip-hint">
        <text class="flip-hint-text">单击翻面</text>
      </view>
    </view>

    <view ink:if="{{phase === 'back'}}" class="card-area card-area-back">
      <view class="card-content">
        <text class="card-text card-text-question-dim">{{frontText}}</text>
        <view class="card-divider"></view>
        <text class="card-text card-text-answer">{{backText}}</text>
        <view ink:if="{{trapVisible}}" class="trap-line">
          <text class="trap-text">易错：{{trapText}}</text>
        </view>
      </view>
      <view class="rating-area">
        <view class="rating-btn {{selectedRating === 0 ? 'rating-selected' : ''}}" bindtap="onRatingTap" data-index="0">
          <text class="rating-label">不会</text>
        </view>
        <view class="gap-xs"></view>
        <view class="rating-btn {{selectedRating === 1 ? 'rating-selected' : ''}}" bindtap="onRatingTap" data-index="1">
          <text class="rating-label">模糊</text>
        </view>
        <view class="gap-xs"></view>
        <view class="rating-btn {{selectedRating === 2 ? 'rating-selected' : ''}}" bindtap="onRatingTap" data-index="2">
          <text class="rating-label">会</text>
        </view>
      </view>
    </view>

    <view ink:if="{{phase === 'done'}}" class="card-area">
      <view class="card-content">
        <text class="done-title">{{modeLabel === '考前模式' ? '考前刷卡完成' : '今日复习完成'}}</text>
        <view class="gap-sm"></view>
        <text class="done-stat">复习{{total}}张</text>
      </view>
    </view>

    <view class="bottom-space"></view>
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
  height: 24px;
  flex-shrink: 0;
}

.status-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 24px;
  flex-shrink: 0;
}

.progress-text {
  font-size: 10px;
  font-weight: 400;
  line-height: 14px;
  font-family: monospace;
  color: rgba(0,255,102,0.48);
}

.gap-status {
  width: 8px;
}

.category-chip {
  font-size: 10px;
  font-weight: 400;
  line-height: 14px;
  color: rgba(0,255,102,0.48);
  padding: 0 4px;
  border: 1px solid rgba(0,255,102,0.24);
  border-radius: 4px;
}

.gap-sm {
  height: 8px;
  flex-shrink: 0;
}

.card-area {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
}

.card-area-back {
  justify-content: flex-start;
}

.card-content {
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
}

.card-text {
  font-size: 14px;
  font-weight: 400;
  line-height: 20px;
  text-align: center;
}

.card-text-front {
  color: rgba(0,255,102,0.72);
}

.card-text-question-dim {
  font-size: 12px;
  color: rgba(0,255,102,0.48);
  line-height: 17px;
}

.card-text-answer {
  color: #00FF66;
}

.card-divider {
  width: 80%;
  height: 1px;
  background-color: rgba(0,255,102,0.24);
  margin: 8px 0;
}

.trap-line {
  margin-top: 6px;
}

.trap-text {
  font-size: 11px;
  font-weight: 400;
  line-height: 15px;
  color: rgba(0,255,102,0.48);
  text-align: center;
}

.flip-hint {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  margin-top: 16px;
}

.flip-hint-text {
  font-size: 12px;
  font-weight: 400;
  line-height: 16px;
  color: rgba(0,255,102,0.48);
}

.rating-area {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  height: 48px;
  flex-shrink: 0;
  margin-top: 8px;
  width: 100%;
  align-self: stretch;
  box-sizing: border-box;
}

.rating-btn {
  display: flex;
  flex-direction: row;
  justify-content: center;
  align-items: center;
  flex: 1 1 0;
  min-width: 0;
  height: 32px;
  border: 1px solid rgba(0,255,102,0.48);
  border-radius: 4px;
  background-color: transparent;
}

.rating-selected {
  border: 2px solid rgba(0,255,102,0.72);
  background-color: rgba(0,255,102,0.12);
}

.rating-label {
  font-size: 11px;
  font-weight: 500;
  line-height: 15px;
  color: rgba(0,255,102,0.72);
}

.rating-selected .rating-label {
  color: #00FF66;
}

.gap-xs {
  width: 4px;
  flex-shrink: 0;
}

.done-title {
  font-size: 16px;
  font-weight: 500;
  line-height: 22px;
  color: #00FF66;
  text-align: center;
}

.done-stat {
  font-size: 14px;
  font-weight: 400;
  line-height: 20px;
  color: rgba(0,255,102,0.72);
  text-align: center;
}

.bottom-space {
  height: 24px;
  flex-shrink: 0;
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
