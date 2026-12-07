# Dream Thali — Gmail API (OAuth 2.0) Setup Guide

Dream Thali sends verification and password-reset emails from `dreamthali.info@gmail.com` over HTTPS (`port 443`) using the official Google Gmail API (`googleapis`), avoiding outbound SMTP port restrictions on Render's Free Plan.

---

## A. Create Google Cloud Project

1. Visit [https://console.cloud.google.com/](https://console.cloud.google.com/) and sign in with `dreamthali.info@gmail.com`.
2. Click the project selector at the top → **New Project**.
3. Set **Project Name** to `Dream Thali` and click **Create**.
4. Select the new `Dream Thali` project.
5. Go to **APIs & Services → Library**, search for **Gmail API**, and click **Enable**.

---

## B. Configure OAuth Consent Screen

1. Go to **APIs & Services → OAuth consent screen** (or **Google Auth Platform → Branding / Audience**).
2. Choose **External** as the User Type (if using a standard `@gmail.com` account) and click **Create**.
3. Fill in:
   - **App name:** `Dream Thali`
   - **User support email:** `dreamthali.info@gmail.com`
   - **Developer contact information:** `dreamthali.info@gmail.com`
4. Under **Scopes** (Data Access), click **Add or Remove Scopes** and add only the minimum required scope:
   ```text
   https://www.googleapis.com/auth/gmail.send
   ```
5. While in **Testing** mode, add `dreamthali.info@gmail.com` under **Test users**.

---

## C. Create OAuth Credentials

1. Go to **APIs & Services → Credentials** (or **Google Auth Platform → Clients**).
2. Click **+ Create Credentials → OAuth client ID**.
3. Select **Application type:** `Web application`.
4. Set **Name:** `Dream Thali Backend`.
5. Under **Authorized redirect URIs**, add the redirect URI you will use to generate the refresh token, for example:
   - `https://developers.google.com/oauthplayground` (recommended if using Google OAuth 2.0 Playground to generate the refresh token)
6. Click **Create** and securely save:
   - **Client ID** (`GOOGLE_CLIENT_ID`)
   - **Client Secret** (`GOOGLE_CLIENT_SECRET`)

---

## D. Generate Refresh Token (`offline` access)

Using Google OAuth 2.0 Playground:

1. Open [https://developers.google.com/oauthplayground](https://developers.google.com/oauthplayground).
2. Click the **gear icon (⚙️)** in the top-right corner:
   - Check **Use your own OAuth credentials**.
   - Paste your **OAuth Client ID** and **OAuth Client Secret**.
3. On the left panel (**Step 1: Select & authorize APIs**), enter:
   ```text
   https://www.googleapis.com/auth/gmail.send
   ```
   and click **Authorize APIs**.
4. Sign in with `dreamthali.info@gmail.com` and grant permission (click **Continue** if Google shows an unverified-app warning during testing).
5. In **Step 2: Exchange authorization code for tokens**, click **Exchange authorization code for tokens**.
6. Copy the **`refresh_token`** value (`GOOGLE_REFRESH_TOKEN`).

> **Security:** Never commit `GOOGLE_CLIENT_SECRET` or `GOOGLE_REFRESH_TOKEN` to GitHub, and never expose them in the Flutter app.

---

## E. Render & Local Environment Configuration

### Local (`backend/.env`)
Add your real values to `backend/.env` (never commit `.env`):
```env
GMAIL_USER=dreamthali.info@gmail.com
GOOGLE_CLIENT_ID=YOUR_GOOGLE_CLIENT_ID
GOOGLE_CLIENT_SECRET=YOUR_GOOGLE_CLIENT_SECRET
GOOGLE_REDIRECT_URI=https://developers.google.com/oauthplayground
GOOGLE_REFRESH_TOKEN=YOUR_GOOGLE_REFRESH_TOKEN
```

### Render (`Render Dashboard → Backend Service → Environment`)
Add the same 5 environment variables in Render:
- `GMAIL_USER` = `dreamthali.info@gmail.com`
- `GOOGLE_CLIENT_ID`
- `GOOGLE_CLIENT_SECRET`
- `GOOGLE_REDIRECT_URI` = `https://developers.google.com/oauthplayground`
- `GOOGLE_REFRESH_TOKEN`

Also ensure `APP_PUBLIC_URL=https://api-snaporder.onrender.com` is set, then click **Save Changes** and trigger **Manual Deploy → Deploy latest commit**.

After deployment, verify:
1. `https://api-snaporder.onrender.com/api/health/mail` (confirms `provider: "gmail_api"` and `configured: true`)
2. `https://api-snaporder.onrender.com/api/test-email?email=your_email@example.com`

---

## Important Google OAuth Restrictions for Production

- **7-Day Refresh Token Expiry in Testing Mode:** While your OAuth consent screen Publishing Status is **Testing**, Google automatically expires refresh tokens after **7 days** when requesting Gmail scopes. Testing mode is **not** a permanent production solution.
- **Sensitive Scope (`gmail.send`):** `https://www.googleapis.com/auth/gmail.send` is classified by Google as a **sensitive/restricted scope**.
- **Publishing to Production vs. Verification:**
  - Clicking **Publish App** moves the app from *Testing* to *In Production* (removing the 7-day token expiry for authorized accounts), **but does not automatically verify the app**.
  - Until Google OAuth verification is completed, users authorizing the app see an "unverified app" warning, and Google may enforce OAuth verification requirements before unrestricted public use.
  - Because only your own backend account (`dreamthali.info@gmail.com`) authorizes the refresh token (customers never sign in via Google OAuth), you should publish the app and complete Google's **OAuth App Verification** (including privacy policy / homepage links and scope justification) for long-term uninterrupted production operation.
