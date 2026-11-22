import { JitsiMeet } from '@tiltio-sas/capacitor-jitsi-meet';

const log = (message) => {
  const output = document.getElementById('log');
  output.textContent = `${new Date().toLocaleTimeString()} ${message}\n${output.textContent}`;
};

JitsiMeet.addListener('conferenceJoined', () => log('conferenceJoined'));
JitsiMeet.addListener('conferenceTerminated', ({ error }) => log(`conferenceTerminated${error ? ` (${error})` : ''}`));
JitsiMeet.addListener('readyToClose', () => log('readyToClose'));

window.join = async () => {
  try {
    await JitsiMeet.join({
      serverURL: document.getElementById('server').value,
      room: document.getElementById('room').value,
      userInfo: { displayName: document.getElementById('name').value },
      audioMuted: true,
      videoMuted: true,
      featureFlags: { 'prejoinpage.enabled': false, 'welcomepage.enabled': false },
    });
    log('join resolved');
  } catch (error) {
    log(`join failed: ${error.message}`);
  }
};

window.expand = () => JitsiMeet.expand();
window.leave = () => JitsiMeet.leave().then(() => log('leave resolved'));
