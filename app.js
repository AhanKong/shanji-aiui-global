import { loadState } from './core/scheduler.js';
export default { onLaunch() { try { loadState(); } catch (e) {} } };
