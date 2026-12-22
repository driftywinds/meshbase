// One list of manual chapters, shared by the sidebar (astro.config.mjs) and the
// home page contents (src/components/GuideHome.astro) so their names never drift.
export const sections = [
  { label: 'Start here', directory: 'start', summary: 'Install the app, pair your first radio and get a reply.' },
  { label: 'Connect & tune', directory: 'radio', summary: 'Choose Bluetooth, USB or Wi-Fi and match your local mesh.' },
  { label: 'Chats & channels', directory: 'chats', summary: 'Send messages, manage the Outbox and follow a channel.' },
  { label: 'Contacts & nodes', directory: 'contacts', summary: 'Find repeaters, organise contacts and watch for adverts.' },
  { label: 'Maps & Field mode', directory: 'maps', summary: 'Save an offline map and record a trail or coverage survey.' },
  { label: 'Telemetry', directory: 'telemetry', summary: 'Compare sensor readings, set alerts and export data.' },
  { label: 'Insights & troubleshooting', directory: 'insights', summary: 'Tell a quiet mesh from a broken connection.' },
  { label: 'Radio tools & administration', directory: 'tools', summary: 'Manage remote nodes and inspect radio activity.' },
  { label: 'App settings & data', directory: 'settings', summary: 'Adjust alerts, customise Chats and restore a backup.' },
  { label: 'Reference', directory: 'reference', summary: 'Look up a term, status or control while you work.' },
];
