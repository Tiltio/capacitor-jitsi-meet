import { WebPlugin } from '@capacitor/core';

import type { JitsiMeetPlugin } from './definitions';

const UNIMPLEMENTED = 'Not implemented on web: use the Jitsi IFrame API.';

/**
 * No web implementation: on the web, embed the conference with the Jitsi IFrame API
 * (https://jitsi.github.io/handbook/docs/dev-guide/dev-guide-iframe).
 */
export class JitsiMeetWeb extends WebPlugin implements JitsiMeetPlugin {
  async join(): Promise<void> {
    throw this.unimplemented(UNIMPLEMENTED);
  }

  async leave(): Promise<void> {
    throw this.unimplemented(UNIMPLEMENTED);
  }

  async expand(): Promise<void> {
    throw this.unimplemented(UNIMPLEMENTED);
  }
}
