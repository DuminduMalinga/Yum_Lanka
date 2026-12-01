import { bootApp } from './boot.js';

const { PORT = '3000', HOST = '127.0.0.1' } = process.env;
let booted;
try {
  booted = bootApp(process.env);
} catch (err) {
  console.error(err.message);
  process.exit(1);
}
const { app, payhere, google, adminToken, mailer } = booted;
app.listen(Number(PORT), HOST, () => {
  console.log(`YumLanka API on http://${HOST}:${PORT}`);
  console.log(`Kitchen page: ${adminToken ? `on, at /admin` : 'off (set ADMIN_TOKEN, 24+ characters)'}`);
  console.log(`Google sign-in: ${google ? 'on' : 'off (see GOOGLE_SIGNIN_SETUP.md)'}`);
  console.log(`Email codes: ${mailer ? 'on' : 'off (set RESEND_API_KEY and MAIL_FROM)'}`);
  console.log(payhere ? `PayHere sandbox: on, public URL ${payhere.publicUrl}` : 'PayHere sandbox: off (see .env.example)');
});
