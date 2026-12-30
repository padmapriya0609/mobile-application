# Node.js MySQL backend

This is the complete backend for the Little Lights application.

1. Create a MySQL database named `little_lights`.
2. Import `../backend/schema.sql`.
3. Copy `.env.example` to `.env` and set MySQL and JWT values.
4. Install and run:

   ```bash
   npm install
   npm start
   ```

5. Run Flutter:

   ```bash
   flutter run --dart-define=AUTH_API_URL=http://10.0.2.2:3000
   ```

Endpoints:
- `POST /auth/register`
- `POST /auth/login`
- `POST /auth/logout`
- `POST /auth/forgot-password`
- `POST /auth/reset-password`
- `GET /children`
- `POST /children`
- `PUT /children/:id`
- `DELETE /children/:id`
- `GET /children/:id/dashboard`
- `GET /children/:id/symptoms`
- `POST /children/:id/symptoms`
- `PUT /children/:childId/symptoms/:symptomId`
- `GET /children/:id/nutrition`
- `PUT /children/:id/nutrition`
- `GET /children/:id/sleep`
- `PUT /children/:id/sleep`
- `GET /children/:id/medications`
- `POST /children/:id/medications`
- `GET /children/:id/allergies`
- `POST /children/:id/allergies`
- `PUT /children/:childId/allergies/:allergyId`
- `GET /children/:id/medical-history`
- `POST /children/:id/medical-history`
- `PUT /children/:childId/medical-history/:historyId`
- `GET /children/:id/documents`
- `POST /children/:id/documents`
- `GET /children/:childId/documents/:documentId`
- `DELETE /children/:childId/documents/:documentId`
- `GET /children/:id/health-journal`
- `PUT /children/:id/health-journal`
- `GET /children/:id/temperatures`
- `POST /children/:id/temperatures`
- `GET /children/:id/health-report`
- `GET /children/:id/appointments`
- `POST /children/:id/appointments`
- `PUT /children/:childId/appointments/:appointmentId`
- `DELETE /children/:childId/appointments/:appointmentId`

For production, replace the development reset-token logging with an email provider.
