# Little Lights

A child care mobile app home screen built with Flutter.

## Run

```bash
cd Source-Code
flutter pub get
flutter run
```

The screen includes:
- a custom app logo
- welcome message and child-friendly illustration
- blue and white responsive design
- Login and Register buttons

## Backend

The complete Node.js/MySQL API is in `node-backend/`.

```bash
cd Source-Code/node-backend
copy .env.example .env
npm install
npm start
```

Import `Source-Code/backend/schema.sql` into MySQL first.
