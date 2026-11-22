import { registerPlugin } from '@capacitor/core';

import type { JitsiMeetPlugin } from './definitions';

const JitsiMeet = registerPlugin<JitsiMeetPlugin>('JitsiMeet', {
  web: () => import('./web').then((m) => new m.JitsiMeetWeb()),
});

export * from './definitions';
export { JitsiMeet };
