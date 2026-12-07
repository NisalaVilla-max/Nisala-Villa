# NISALA VILLA – Luxury Boutique Villa Website & Online Booking System

A complete, database-backed luxury hospitality web application and administration console for **NISALA VILLA**, Aluthgama, Sri Lanka.

## Quick Start (Zero External Dependencies on macOS)

```bash
./start.sh
```

Then open:
- **Public Website:** `http://127.0.0.1:4567/`
- **Administration Dashboard:** `http://127.0.0.1:4567/admin.html`

### Initial Admin Credentials
- **Username:** `admin`
- **Password:** `NisalaAdmin2026!`
*(Change this immediately under **H. Roles, Logs & Backup** or via the user editor once signed in.)*

## Key Architecture
- **Backend:** Ruby HTTP Server (`server.rb`, `lib/public_api.rb`, `lib/admin_api.rb`, `lib/pricing.rb`, `lib/auth.rb`, `lib/notifications.rb`)
- **Database:** SQLite 3 (`db/schema.sql`, `db/nisala_villa.sqlite3`) with WAL mode and `Mutex` + atomic availability verification to prevent double bookings.
- **Security:** PBKDF2-HMAC-SHA256 password hashing (120,000 iterations), HMAC-SHA256 signed `HttpOnly` session cookies, CSRF token enforcement on admin mutations, parameterized/strictly escaped SQL bindings, and path traversal guards.
- **SSL/HTTPS Deployment:** Place behind Nginx or Caddy on your production server:
  ```caddyfile
  nisalavilla.lk {
    reverse_proxy 127.0.0.1:4567
  }
  ```

## Editable Placeholder Defaults
All initial sample room details, LKR rates, dining menu items, promotional offers, bank transfer instructions, PayHere Merchant ID, and SMTP email settings are editable directly from the **Administration Dashboard** without modifying code.
