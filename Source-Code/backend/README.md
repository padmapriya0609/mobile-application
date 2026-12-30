# PHP registration backend

1. Import `schema.sql` into your MySQL database.
2. Copy `config.example.php` to `config.php`.
3. Replace the example database credentials in `config.php`.
4. Start PHP locally:

   ```bash
   php -S 0.0.0.0:8000
   ```

5. Run Flutter with the API URL:

   ```bash
   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/backend/register.php
   ```

For a physical phone, use this computer's LAN IP instead of `10.0.2.2`.
