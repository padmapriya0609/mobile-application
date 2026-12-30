require('dotenv').config();

const crypto = require('crypto');
const express = require('express');
const helmet = require('helmet');
const cors = require('cors');
const rateLimit = require('express-rate-limit');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const mysql = require('mysql2/promise');
const multer = require('multer');
const fs = require('fs');
const path = require('path');

const app = express();
const port = Number(process.env.PORT || 3000);

app.disable('x-powered-by');
app.use(helmet());
app.use(express.json({ limit: '16kb' }));
app.use(
  cors({
    origin: process.env.CORS_ORIGIN || false,
    methods: ['GET', 'POST', 'PUT', 'DELETE'],
  }),
);

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 10,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
});

const pool = mysql.createPool({
  host: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 3306),
  database: process.env.DB_NAME,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  waitForConnections: true,
  connectionLimit: 10,
  charset: 'utf8mb4',
});

const documentUploadDirectory = path.join(__dirname, 'secure-uploads');
fs.mkdirSync(documentUploadDirectory, { recursive: true });

const documentUpload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024, files: 1 },
  fileFilter: (_request, file, callback) => {
    if (
      file.mimetype === 'application/pdf' ||
      path.extname(file.originalname).toLowerCase() === '.pdf'
    ) {
      return callback(null, true);
    }
    return callback(new Error('Only PDF documents are allowed'));
  },
});

function validateConfig() {
  if (!process.env.JWT_SECRET) {
    throw new Error('JWT_SECRET is required');
  }
  if (!process.env.DB_NAME || !process.env.DB_USER) {
    throw new Error('MySQL database configuration is required');
  }
}

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

async function authenticate(request, response, next) {
  const authorization = request.headers.authorization || '';
  const token = authorization.startsWith('Bearer ')
    ? authorization.slice(7)
    : '';

  if (!token) {
    return response.status(401).json({ message: 'Authorization token required' });
  }

  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET, {
      issuer: 'little-lights',
    });
    const [sessions] = await pool.execute(
      'SELECT 1 FROM auth_sessions WHERE jti = ? AND parent_id = ? AND expires_at > UTC_TIMESTAMP() LIMIT 1',
      [decoded.jti, decoded.sub],
    );
    if (!sessions.length) {
      return response.status(401).json({ message: 'Invalid or expired session' });
    }
    request.parentId = Number(decoded.sub);
    return next();
  } catch (_error) {
    return response.status(401).json({ message: 'Invalid or expired session' });
  }
}

function calculateAge(dateOfBirth) {
  const today = new Date();
  let age = today.getUTCFullYear() - dateOfBirth.getUTCFullYear();
  const beforeBirthday =
    today.getUTCMonth() < dateOfBirth.getUTCMonth() ||
    (today.getUTCMonth() === dateOfBirth.getUTCMonth() &&
      today.getUTCDate() < dateOfBirth.getUTCDate());
  if (beforeBirthday) age -= 1;
  return age;
}

function validateChild(body) {
  const name = typeof body.name === 'string' ? body.name.trim() : '';
  const gender =
    typeof body.gender === 'string' ? body.gender.trim() : '';
  const dateOfBirth =
    typeof body.dateOfBirth === 'string' ? body.dateOfBirth.trim() : '';

  if (name.length < 2 || name.length > 100) {
    return { message: 'Child name must be between 2 and 100 characters' };
  }
  if (!['Male', 'Female', 'Other'].includes(gender)) {
    return { message: 'Gender must be Male, Female, or Other' };
  }
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateOfBirth)) {
    return { message: 'Date of birth must use YYYY-MM-DD format' };
  }

  const birthDate = new Date(`${dateOfBirth}T00:00:00Z`);
  if (
    Number.isNaN(birthDate.getTime()) ||
    birthDate.toISOString().slice(0, 10) !== dateOfBirth
  ) {
    return { message: 'Enter a valid date of birth' };
  }
  const today = new Date();
  if (birthDate > today) {
    return { message: 'Date of birth cannot be in the future' };
  }

  const calculatedAge = calculateAge(birthDate);
  if (calculatedAge < 0 || calculatedAge > 120) {
    return { message: 'Enter a valid age for the child' };
  }

  return {
    value: {
      name,
      age: calculatedAge,
      gender,
      dateOfBirth,
    },
  };
}

app.get('/health', (_request, response) => {
  response.json({ status: 'ok' });
});

app.post('/auth/register', authLimiter, async (request, response) => {
  const name =
    typeof request.body.name === 'string'
      ? request.body.name.trim()
      : '';
  const email = normalizeEmail(request.body.email);
  const phone =
    typeof request.body.phone === 'string'
      ? request.body.phone.trim()
      : '';
  const password =
    typeof request.body.password === 'string'
      ? request.body.password
      : '';
  const phoneDigits = phone.replace(/\D/g, '');

  if (name.length < 2 || name.length > 100) {
    return response.status(422).json({
      message: 'Please enter a valid name',
    });
  }
  if (
    !email ||
    !/^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/.test(email)
  ) {
    return response.status(422).json({
      message: 'Please enter a valid email',
    });
  }
  if (phoneDigits.length < 7 || phoneDigits.length > 15) {
    return response.status(422).json({
      message: 'Please enter a valid phone number',
    });
  }
  if (
    password.length < 8 ||
    !/[A-Za-z]/.test(password) ||
    !/[0-9]/.test(password)
  ) {
    return response.status(422).json({
      message:
        'Password must have at least 8 characters, one letter and one number',
    });
  }

  try {
    const [existing] = await pool.execute(
      'SELECT id FROM parents WHERE email = ? LIMIT 1',
      [email],
    );
    if (existing.length) {
      return response.status(409).json({
        message: 'An account already exists for this email',
      });
    }

    const passwordHash = await bcrypt.hash(password, 12);
    const [result] = await pool.execute(
      'INSERT INTO parents (name, email, phone, password_hash) VALUES (?, ?, ?, ?)',
      [name, email, phone, passwordHash],
    );
    return response.status(201).json({
      message: 'Registration completed successfully',
      parentId: result.insertId,
    });
  } catch (error) {
    console.error('Parent registration failed:', error);
    return response.status(500).json({
      message: 'Registration could not be completed',
    });
  }
});

app.post('/auth/login', authLimiter, async (request, response) => {
  const email = normalizeEmail(request.body.email);
  const password =
    typeof request.body.password === 'string' ? request.body.password : '';

  if (!email || !password) {
    return response.status(400).json({
      message: 'Email and password are required',
    });
  }

  try {
    const [rows] = await pool.execute(
      'SELECT id, name, email, password_hash FROM parents WHERE email = ? LIMIT 1',
      [email],
    );
    if (!rows.length) {
      return response.status(401).json({ message: 'Invalid email or password' });
    }

    const parent = rows[0];
    const validPassword = await bcrypt.compare(password, parent.password_hash);
    if (!validPassword) {
      return response.status(401).json({ message: 'Invalid email or password' });
    }

    const token = jwt.sign(
      { sub: String(parent.id), email: parent.email },
      process.env.JWT_SECRET,
      {
        expiresIn: '2h',
        issuer: 'little-lights',
        jwtid: crypto.randomBytes(32).toString('hex'),
      },
    );
    const decoded = jwt.decode(token);
    await pool.execute(
      'INSERT INTO auth_sessions (jti, parent_id, expires_at) VALUES (?, ?, UTC_TIMESTAMP() + INTERVAL 2 HOUR)',
      [decoded.jti, parent.id],
    );

    return response.json({
      token,
      parent: {
        id: parent.id,
        name: parent.name,
        email: parent.email,
      },
    });
  } catch (error) {
    console.error('Login failed:', error);
    return response.status(500).json({
      message: 'Authentication could not be completed',
    });
  }
});

app.post('/auth/forgot-password', authLimiter, async (request, response) => {
  const email = normalizeEmail(request.body.email);
  const genericMessage =
    'If an account exists, password reset instructions were sent';

  if (!email) {
    return response.status(400).json({ message: 'Email is required' });
  }

  try {
    const [rows] = await pool.execute(
      'SELECT id FROM parents WHERE email = ? LIMIT 1',
      [email],
    );
    if (rows.length) {
      const resetToken = crypto.randomBytes(32).toString('hex');
      const resetTokenHash = crypto
        .createHash('sha256')
        .update(resetToken)
        .digest('hex');

      await pool.execute(
        'UPDATE parents SET reset_token_hash = ?, reset_token_expires_at = DATE_ADD(UTC_TIMESTAMP(), INTERVAL 30 MINUTE) WHERE id = ?',
        [resetTokenHash, rows[0].id],
      );

      // Replace this block with an email provider in production.
      if (process.env.NODE_ENV !== 'production') {
        console.log(
          `Development password reset token for ${email}: ${resetToken}`,
        );
      }
    }

    return response.json({ message: genericMessage });
  } catch (error) {
    console.error('Password reset request failed:', error);
    return response.status(500).json({
      message: 'Password reset could not be requested',
    });
  }
});

app.post('/auth/reset-password', authLimiter, async (request, response) => {
  const token =
    typeof request.body.token === 'string' ? request.body.token : '';
  const password =
    typeof request.body.password === 'string' ? request.body.password : '';

  if (
    token.length !== 64 ||
    password.length < 8 ||
    !/[A-Za-z]/.test(password) ||
    !/[0-9]/.test(password)
  ) {
    return response.status(422).json({
      message:
        'Token is invalid or password must contain at least 8 characters, a letter, and a number',
    });
  }

  const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
  try {
    const [rows] = await pool.execute(
      'SELECT id FROM parents WHERE reset_token_hash = ? AND reset_token_expires_at > UTC_TIMESTAMP() LIMIT 1',
      [tokenHash],
    );
    if (!rows.length) {
      return response.status(400).json({
        message: 'Reset link is invalid or has expired',
      });
    }

    const passwordHash = await bcrypt.hash(password, 12);
    await pool.execute(
      'UPDATE parents SET password_hash = ?, reset_token_hash = NULL, reset_token_expires_at = NULL WHERE id = ?',
      [passwordHash, rows[0].id],
    );
    return response.json({ message: 'Password updated successfully' });
  } catch (error) {
    console.error('Password reset failed:', error);
    return response.status(500).json({
      message: 'Password could not be updated',
    });
  }
});

app.post('/auth/logout', async (request, response) => {
  const authorization = request.headers.authorization || '';
  const token = authorization.startsWith('Bearer ')
    ? authorization.slice(7)
    : '';

  if (!token) {
    return response.status(400).json({ message: 'Authorization token required' });
  }

  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET, {
      issuer: 'little-lights',
    });

    await pool.execute(
      'DELETE FROM auth_sessions WHERE jti = ? AND parent_id = ?',
      [decoded.jti, decoded.sub],
    );
    return response.json({ message: 'Logged out successfully' });
  } catch (_error) {
    return response.status(401).json({ message: 'Invalid or expired session' });
  }
});

app.get('/children', authenticate, async (request, response) => {
  try {
    const [rows] = await pool.execute(
      'SELECT id, name, age, gender, DATE_FORMAT(date_of_birth, "%Y-%m-%d") AS dateOfBirth, created_at, updated_at FROM children WHERE parent_id = ? ORDER BY created_at DESC',
      [request.parentId],
    );
    return response.json({ children: rows });
  } catch (error) {
    console.error('Could not list children:', error);
    return response.status(500).json({
      message: 'Child profiles could not be loaded',
    });
  }
});

app.get(
  '/children/:id/health-report',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response.status(400).json({ message: 'Invalid child profile ID' });
    }

    try {
      const [childRows] = await pool.execute(
        'SELECT id, name, age, gender, DATE_FORMAT(date_of_birth, "%Y-%m-%d") AS dateOfBirth FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!childRows.length) {
        return response.status(404).json({ message: 'Child profile not found' });
      }

      const [symptoms] = await pool.execute(
        'SELECT symptom, severity, description, observation_details AS observationDetails, notes, duration_value AS durationValue, duration_unit AS durationUnit, status, DATE_FORMAT(onset_at, "%Y-%m-%d %H:%i") AS onsetAt, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_symptoms WHERE child_id = ? ORDER BY recorded_at DESC',
        [childId],
      );
      const [temperatures] = await pool.execute(
        'SELECT temperature_celsius AS temperatureCelsius, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_temperature_readings WHERE child_id = ? ORDER BY recorded_at DESC',
        [childId],
      );
      const [medications] = await pool.execute(
        'SELECT medicine_name AS medicineName, prescribed_dosage AS prescribedDosage, prescriber, notes, DATE_FORMAT(given_at, "%Y-%m-%d %H:%i") AS givenAt FROM child_medication_records WHERE child_id = ? ORDER BY given_at DESC',
        [childId],
      );
      const [medicalHistory] = await pool.execute(
        'SELECT record_type AS type, title, description, provider, hospital, status, notes, DATE_FORMAT(occurred_on, "%Y-%m-%d") AS occurredOn, DATE_FORMAT(resolved_on, "%Y-%m-%d") AS resolvedOn FROM child_medical_history WHERE child_id = ? ORDER BY COALESCE(occurred_on, "1900-01-01") DESC',
        [childId],
      );
      const [appointments] = await pool.execute(
        'SELECT provider AS doctorName, location AS hospital, status, DATE_FORMAT(appointment_at, "%Y-%m-%d %H:%i") AS appointmentAt FROM child_appointments WHERE child_id = ? ORDER BY appointment_at DESC',
        [childId],
      );

      return response.json({
        child: childRows[0],
        generatedAt: new Date().toISOString(),
        symptoms,
        temperatures,
        medications,
        medicalHistory,
        appointments,
      });
    } catch (error) {
      console.error('Could not generate health report:', error);
      return response.status(500).json({
        message: 'Child health report could not be generated',
      });
    }
  },
);

app.get('/children/:id/dashboard', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [childRows] = await pool.execute(
      'SELECT id, name, age, gender, DATE_FORMAT(date_of_birth, "%Y-%m-%d") AS dateOfBirth FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!childRows.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [symptoms] = await pool.execute(
      'SELECT symptom, description, observation_details AS observationDetails, severity, notes, DATE_FORMAT(onset_at, "%Y-%m-%d %H:%i") AS onsetAt, duration_value AS durationValue, duration_unit AS durationUnit, status, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_symptoms WHERE child_id = ? ORDER BY recorded_at DESC LIMIT 3',
      [childId],
    );
    const [temperatures] = await pool.execute(
      'SELECT temperature_celsius AS temperatureCelsius, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_temperature_readings WHERE child_id = ? ORDER BY recorded_at DESC LIMIT 1',
      [childId],
    );
    const [appointments] = await pool.execute(
      'SELECT title, provider, location, status, DATE_FORMAT(appointment_at, "%Y-%m-%d %H:%i") AS appointmentAt FROM child_appointments WHERE child_id = ? AND appointment_at >= UTC_TIMESTAMP() AND status != "Cancelled" ORDER BY appointment_at ASC LIMIT 1',
      [childId],
    );

    return response.json({
      child: childRows[0],
      recentSymptoms: symptoms,
      latestTemperature: temperatures[0] || null,
      upcomingAppointment: appointments[0] || null,
    });
  } catch (error) {
    console.error('Could not load child dashboard:', error);
    return response.status(500).json({
      message: 'Child health dashboard could not be loaded',
    });
  }
});

app.get('/children/:id/temperatures', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, temperature_celsius AS temperatureCelsius, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_temperature_readings WHERE child_id = ? ORDER BY recorded_at DESC, id DESC',
      [childId],
    );
    return response.json({ temperatures: rows });
  } catch (error) {
    console.error('Could not load temperature records:', error);
    return response.status(500).json({
      message: 'Temperature records could not be loaded',
    });
  }
});

app.post('/children/:id/temperatures', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const celsius = Number(request.body.temperatureCelsius);
  const recordedAtValue =
    typeof request.body.recordedAt === 'string'
      ? new Date(request.body.recordedAt)
      : new Date();

  if (!Number.isFinite(celsius) || celsius < 30 || celsius > 45) {
    return response.status(422).json({
      message: 'Temperature must be between 30 and 45 degrees Celsius',
    });
  }
  if (
    Number.isNaN(recordedAtValue.getTime()) ||
    recordedAtValue > new Date()
  ) {
    return response.status(422).json({
      message: 'Temperature date and time must be valid and cannot be in the future',
    });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const recordedAt =
      recordedAtValue.toISOString().slice(0, 19).replace('T', ' ');
    const [result] = await pool.execute(
      'INSERT INTO child_temperature_readings (child_id, temperature_celsius, recorded_at) VALUES (?, ?, ?)',
      [childId, celsius.toFixed(1), recordedAt],
    );
    return response.status(201).json({
      message: 'Temperature recorded',
      temperatureId: result.insertId,
    });
  } catch (error) {
    console.error('Could not save temperature record:', error);
    return response.status(500).json({
      message: 'Temperature could not be recorded',
    });
  }
});

app.get('/children/:id/sleep', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, DATE_FORMAT(record_date, "%Y-%m-%d") AS recordDate, sleep_hours AS sleepHours, DATE_FORMAT(wake_time, "%H:%i") AS wakeTime, interruptions, sleep_quality AS sleepQuality, notes FROM child_sleep_records WHERE child_id = ? ORDER BY record_date DESC, id DESC',
      [childId],
    );
    return response.json({ records: rows });
  } catch (error) {
    console.error('Could not load sleep records:', error);
    return response.status(500).json({
      message: 'Sleep records could not be loaded',
    });
  }
});

app.put('/children/:id/sleep', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const recordDate =
    typeof request.body.recordDate === 'string'
      ? request.body.recordDate
      : '';
  const sleepHours = Number(request.body.sleepHours);
  const wakeTime =
    typeof request.body.wakeTime === 'string'
      ? request.body.wakeTime
      : '';
  const interruptions = Number(request.body.interruptions);
  const allowedQuality = ['Poor', 'Fair', 'Good', 'Excellent'];
  const sleepQuality =
    typeof request.body.sleepQuality === 'string'
      ? request.body.sleepQuality
      : '';
  const notes =
    typeof request.body.notes === 'string'
      ? request.body.notes.trim().slice(0, 500)
      : '';

  if (!/^\d{4}-\d{2}-\d{2}$/.test(recordDate)) {
    return response.status(422).json({
      message: 'Record date must use YYYY-MM-DD format',
    });
  }
  const date = new Date(`${recordDate}T00:00:00Z`);
  if (
    Number.isNaN(date.getTime()) ||
    date.toISOString().slice(0, 10) !== recordDate ||
    date > new Date()
  ) {
    return response.status(422).json({
      message: 'Record date must be valid and cannot be in the future',
    });
  }
  if (!Number.isFinite(sleepHours) || sleepHours <= 0 || sleepHours > 24) {
    return response.status(422).json({
      message: 'Sleeping hours must be greater than 0 and no more than 24',
    });
  }
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(wakeTime)) {
    return response.status(422).json({
      message: 'Wake-up time must use HH:mm format',
    });
  }
  if (
    !Number.isInteger(interruptions) ||
    interruptions < 0 ||
    interruptions > 50
  ) {
    return response.status(422).json({
      message: 'Interruptions must be between 0 and 50',
    });
  }
  if (!allowedQuality.includes(sleepQuality)) {
    return response.status(422).json({
      message: 'Sleep quality must be Poor, Fair, Good, or Excellent',
    });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    await pool.execute(
      'INSERT INTO child_sleep_records (child_id, record_date, sleep_hours, wake_time, interruptions, sleep_quality, notes) VALUES (?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE sleep_hours = VALUES(sleep_hours), wake_time = VALUES(wake_time), interruptions = VALUES(interruptions), sleep_quality = VALUES(sleep_quality), notes = VALUES(notes)',
      [
        childId,
        recordDate,
        sleepHours,
        `${wakeTime}:00`,
        interruptions,
        sleepQuality,
        notes || null,
      ],
    );
    return response.json({ message: 'Sleep record saved' });
  } catch (error) {
    console.error('Could not save sleep record:', error);
    return response.status(500).json({
      message: 'Sleep record could not be saved',
    });
  }
});

function validateMedicalHistoryBody(body) {
  const type =
    typeof body.type === 'string' ? body.type : '';
  const title =
    typeof body.title === 'string' ? body.title.trim().slice(0, 150) : '';
  const description =
    typeof body.description === 'string'
      ? body.description.trim().slice(0, 1000)
      : '';
  const occurredOn =
    typeof body.occurredOn === 'string' ? body.occurredOn : null;
  const resolvedOn =
    typeof body.resolvedOn === 'string' ? body.resolvedOn : null;
  const provider =
    typeof body.provider === 'string'
      ? body.provider.trim().slice(0, 150)
      : '';
  const hospital =
    typeof body.hospital === 'string'
      ? body.hospital.trim().slice(0, 150)
      : '';
  const status =
    typeof body.status === 'string' ? body.status : '';
  const notes =
    typeof body.notes === 'string' ? body.notes.trim().slice(0, 500) : '';

  if (!['Illness', 'Surgery', 'Medical condition'].includes(type)) {
    return { message: 'Record type is invalid' };
  }
  if (title.length < 2) {
    return { message: 'A name or title is required' };
  }
  if (!['Active', 'Resolved', 'Ongoing', 'Unknown'].includes(status)) {
    return { message: 'Status is invalid' };
  }
  for (const dateValue of [occurredOn, resolvedOn]) {
    if (dateValue !== null) {
      if (
        !/^\d{4}-\d{2}-\d{2}$/.test(dateValue) ||
        dateValue > new Date().toISOString().slice(0, 10)
      ) {
        return { message: 'Dates must be valid and cannot be in the future' };
      }
    }
  }
  if (
    occurredOn &&
    resolvedOn &&
    resolvedOn < occurredOn
  ) {
    return { message: 'Resolved date cannot be before the occurred date' };
  }

  return {
    value: {
      type,
      title,
      description,
      occurredOn,
      resolvedOn,
      provider,
      hospital,
      status,
      notes,
    },
  };
}

app.get(
  '/children/:id/health-journal',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response
        .status(400)
        .json({ message: 'Invalid child profile ID' });
    }

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response
          .status(404)
          .json({ message: 'Child profile not found' });
      }

      const [rows] = await pool.execute(
        'SELECT id, DATE_FORMAT(journal_date, "%Y-%m-%d") AS journalDate, observations, symptoms, notes FROM child_health_journal WHERE child_id = ? ORDER BY journal_date DESC, id DESC',
        [childId],
      );
      return response.json({ records: rows });
    } catch (error) {
      console.error('Could not load health journal:', error);
      return response.status(500).json({
        message: 'Health journal could not be loaded',
      });
    }
  },
);

app.put(
  '/children/:id/health-journal',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response
        .status(400)
        .json({ message: 'Invalid child profile ID' });
    }

    const journalDate =
      typeof request.body.journalDate === 'string'
        ? request.body.journalDate
        : '';
    const observations =
      typeof request.body.observations === 'string'
        ? request.body.observations.trim().slice(0, 1000)
        : '';
    const symptoms = Array.isArray(request.body.symptoms)
      ? [...new Set(
          request.body.symptoms
            .filter((symptom) => typeof symptom === 'string')
            .map((symptom) => symptom.trim())
            .filter(Boolean),
        )]
      : [];
    const notes =
      typeof request.body.notes === 'string'
        ? request.body.notes.trim().slice(0, 1000)
        : '';

    if (!/^\d{4}-\d{2}-\d{2}$/.test(journalDate)) {
      return response.status(422).json({
        message: 'Journal date must use YYYY-MM-DD format',
      });
    }
    const date = new Date(`${journalDate}T00:00:00Z`);
    if (
      Number.isNaN(date.getTime()) ||
      date.toISOString().slice(0, 10) !== journalDate ||
      date > new Date()
    ) {
      return response.status(422).json({
        message: 'Journal date must be valid and cannot be in the future',
      });
    }
    if (!observations) {
      return response.status(422).json({
        message: 'Daily observations are required',
      });
    }
    if (symptoms.some((symptom) => symptom.length > 100)) {
      return response.status(422).json({
        message: 'Each symptom entry is too long',
      });
    }

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response
          .status(404)
          .json({ message: 'Child profile not found' });
      }

      await pool.execute(
        'INSERT INTO child_health_journal (child_id, journal_date, observations, symptoms, notes) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE observations = VALUES(observations), symptoms = VALUES(symptoms), notes = VALUES(notes)',
        [
          childId,
          journalDate,
          observations,
          symptoms.join(', ') || null,
          notes || null,
        ],
      );
      return response.json({ message: 'Daily health journal saved' });
    } catch (error) {
      console.error('Could not save health journal:', error);
      return response.status(500).json({
        message: 'Health journal could not be saved',
      });
    }
  },
);

app.get('/children/:id/medical-history', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, record_type AS type, title, description, DATE_FORMAT(occurred_on, "%Y-%m-%d") AS occurredOn, DATE_FORMAT(resolved_on, "%Y-%m-%d") AS resolvedOn, provider, hospital, status, notes FROM child_medical_history WHERE child_id = ? ORDER BY COALESCE(occurred_on, "1900-01-01") DESC, id DESC',
      [childId],
    );
    return response.json({ records: rows });
  } catch (error) {
    console.error('Could not load medical history:', error);
    return response.status(500).json({
      message: 'Medical history could not be loaded',
    });
  }
});

app.post('/children/:id/medical-history', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }
  const validation = validateMedicalHistoryBody(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }

  const value = validation.value;
  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [result] = await pool.execute(
      'INSERT INTO child_medical_history (child_id, record_type, title, description, occurred_on, resolved_on, provider, hospital, status, notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        childId,
        value.type,
        value.title,
        value.description || null,
        value.occurredOn,
        value.resolvedOn,
        value.provider || null,
        value.hospital || null,
        value.status,
        value.notes || null,
      ],
    );
    return response.status(201).json({
      message: 'Medical history added',
      historyId: result.insertId,
    });
  } catch (error) {
    console.error('Could not save medical history:', error);
    return response.status(500).json({
      message: 'Medical history could not be saved',
    });
  }
});

app.put('/children/:childId/medical-history/:historyId', authenticate, async (request, response) => {
  const childId = Number(request.params.childId);
  const historyId = Number(request.params.historyId);
  if (
    !Number.isInteger(childId) ||
    childId < 1 ||
    !Number.isInteger(historyId) ||
    historyId < 1
  ) {
    return response.status(400).json({ message: 'Invalid medical history ID' });
  }

  const validation = validateMedicalHistoryBody(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }
  const value = validation.value;

  try {
    const [result] = await pool.execute(
      'UPDATE child_medical_history mh JOIN children c ON c.id = mh.child_id SET mh.record_type = ?, mh.title = ?, mh.description = ?, mh.occurred_on = ?, mh.resolved_on = ?, mh.provider = ?, mh.hospital = ?, mh.status = ?, mh.notes = ? WHERE mh.id = ? AND mh.child_id = ? AND c.parent_id = ?',
      [
        value.type,
        value.title,
        value.description || null,
        value.occurredOn,
        value.resolvedOn,
        value.provider || null,
        value.hospital || null,
        value.status,
        value.notes || null,
        historyId,
        childId,
        request.parentId,
      ],
    );
    if (result.affectedRows === 0) {
      return response.status(404).json({
        message: 'Medical history record not found',
      });
    }
    return response.json({ message: 'Medical history updated' });
  } catch (error) {
    console.error('Could not update medical history:', error);
    return response.status(500).json({
      message: 'Medical history could not be updated',
    });
  }
});

app.get('/children/:id/allergies', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, allergy_category AS category, allergen, reaction, severity, diagnosed_by AS diagnosedBy, notes, is_active AS isActive FROM child_allergies WHERE child_id = ? ORDER BY is_active DESC, updated_at DESC',
      [childId],
    );
    return response.json({ records: rows });
  } catch (error) {
    console.error('Could not load allergy records:', error);
    return response.status(500).json({
      message: 'Allergy information could not be loaded',
    });
  }
});

function validateAllergyBody(body) {
  const category =
    typeof body.category === 'string' ? body.category : '';
  const allergen =
    typeof body.allergen === 'string' ? body.allergen.trim().slice(0, 150) : '';
  const reaction =
    typeof body.reaction === 'string' ? body.reaction.trim().slice(0, 500) : '';
  const severity =
    typeof body.severity === 'string' ? body.severity : '';
  const diagnosedBy =
    typeof body.diagnosedBy === 'string'
      ? body.diagnosedBy.trim().slice(0, 150)
      : '';
  const notes =
    typeof body.notes === 'string' ? body.notes.trim().slice(0, 500) : '';
  const isActive =
    typeof body.isActive === 'boolean' ? body.isActive : true;

  if (!['Food', 'Medicine', 'Other'].includes(category)) {
    return { message: 'Allergy type must be Food, Medicine, or Other' };
  }
  if (allergen.length < 2) {
    return { message: 'Allergen name is required' };
  }
  if (!['Mild', 'Moderate', 'Severe'].includes(severity)) {
    return { message: 'Severity must be Mild, Moderate, or Severe' };
  }

  return {
    value: {
      category,
      allergen,
      reaction,
      severity,
      diagnosedBy,
      notes,
      isActive,
    },
  };
}

app.post('/children/:id/allergies', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const validation = validateAllergyBody(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }

  const value = validation.value;
  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [result] = await pool.execute(
      'INSERT INTO child_allergies (child_id, allergy_category, allergen, reaction, severity, diagnosed_by, notes, is_active) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        childId,
        value.category,
        value.allergen,
        value.reaction || null,
        value.severity,
        value.diagnosedBy || null,
        value.notes || null,
        value.isActive,
      ],
    );
    return response.status(201).json({
      message: 'Allergy added',
      allergyId: result.insertId,
    });
  } catch (error) {
    console.error('Could not save allergy:', error);
    return response.status(500).json({
      message: 'Allergy information could not be saved',
    });
  }
});

app.put('/children/:childId/allergies/:allergyId', authenticate, async (request, response) => {
  const childId = Number(request.params.childId);
  const allergyId = Number(request.params.allergyId);
  if (
    !Number.isInteger(childId) ||
    childId < 1 ||
    !Number.isInteger(allergyId) ||
    allergyId < 1
  ) {
    return response.status(400).json({ message: 'Invalid allergy record ID' });
  }

  const validation = validateAllergyBody(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }

  const value = validation.value;
  try {
    const [result] = await pool.execute(
      'UPDATE child_allergies ca JOIN children c ON c.id = ca.child_id SET ca.allergy_category = ?, ca.allergen = ?, ca.reaction = ?, ca.severity = ?, ca.diagnosed_by = ?, ca.notes = ?, ca.is_active = ? WHERE ca.id = ? AND ca.child_id = ? AND c.parent_id = ?',
      [
        value.category,
        value.allergen,
        value.reaction || null,
        value.severity,
        value.diagnosedBy || null,
        value.notes || null,
        value.isActive,
        allergyId,
        childId,
        request.parentId,
      ],
    );
    if (result.affectedRows === 0) {
      return response.status(404).json({
        message: 'Allergy record not found',
      });
    }
    return response.json({ message: 'Allergy details updated' });
  } catch (error) {
    console.error('Could not update allergy:', error);
    return response.status(500).json({
      message: 'Allergy information could not be updated',
    });
  }
});

app.get('/children/:id/medications', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, medicine_name AS medicineName, prescribed_dosage AS prescribedDosage, DATE_FORMAT(given_at, "%Y-%m-%d %H:%i") AS givenAt, prescriber, notes FROM child_medication_records WHERE child_id = ? ORDER BY given_at DESC, id DESC',
      [childId],
    );
    return response.json({ records: rows });
  } catch (error) {
    console.error('Could not load medication records:', error);
    return response.status(500).json({
      message: 'Medication history could not be loaded',
    });
  }
});

app.post('/children/:id/medications', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const medicineName =
    typeof request.body.medicineName === 'string'
      ? request.body.medicineName.trim().slice(0, 150)
      : '';
  const prescribedDosage =
    typeof request.body.prescribedDosage === 'string'
      ? request.body.prescribedDosage.trim().slice(0, 100)
      : '';
  const prescriber =
    typeof request.body.prescriber === 'string'
      ? request.body.prescriber.trim().slice(0, 150)
      : '';
  const notes =
    typeof request.body.notes === 'string'
      ? request.body.notes.trim().slice(0, 500)
      : '';
  const givenAtValue =
    typeof request.body.givenAt === 'string'
      ? new Date(request.body.givenAt)
      : new Date();

  if (medicineName.length < 2) {
    return response.status(422).json({
      message: 'Medicine name is required',
    });
  }
  if (!prescribedDosage) {
    return response.status(422).json({
      message: 'Prescribed dosage is required',
    });
  }
  if (
    Number.isNaN(givenAtValue.getTime()) ||
    givenAtValue > new Date()
  ) {
    return response.status(422).json({
      message: 'Medication date and time must be valid and cannot be in the future',
    });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const givenAt =
      givenAtValue.toISOString().slice(0, 19).replace('T', ' ');
    const [result] = await pool.execute(
      'INSERT INTO child_medication_records (child_id, medicine_name, prescribed_dosage, given_at, prescriber, notes) VALUES (?, ?, ?, ?, ?, ?)',
      [
        childId,
        medicineName,
        prescribedDosage,
        givenAt,
        prescriber || null,
        notes || null,
      ],
    );
    return response.status(201).json({
      message: 'Medication history saved',
      medicationId: result.insertId,
    });
  } catch (error) {
    console.error('Could not save medication record:', error);
    return response.status(500).json({
      message: 'Medication record could not be saved',
    });
  }
});

app.get('/children/:id/nutrition', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, DATE_FORMAT(record_date, "%Y-%m-%d") AS recordDate, meals, appetite, water_ml AS waterMl, notes FROM child_daily_nutrition WHERE child_id = ? ORDER BY record_date DESC, id DESC',
      [childId],
    );
    return response.json({ records: rows });
  } catch (error) {
    console.error('Could not load nutrition records:', error);
    return response.status(500).json({
      message: 'Daily food and water records could not be loaded',
    });
  }
});

app.put('/children/:id/nutrition', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const recordDate =
    typeof request.body.recordDate === 'string'
      ? request.body.recordDate
      : '';
  const meals = Array.isArray(request.body.meals)
    ? [...new Set(request.body.meals.filter(
        (meal) => typeof meal === 'string',
      ))]
    : [];
  const allowedAppetites = ['Low', 'Normal', 'Good', 'Excellent'];
  const appetite =
    typeof request.body.appetite === 'string'
      ? request.body.appetite
      : '';
  const waterMl = Number(request.body.waterMl);
  const notes =
    typeof request.body.notes === 'string'
      ? request.body.notes.trim().slice(0, 500)
      : '';

  if (!/^\d{4}-\d{2}-\d{2}$/.test(recordDate)) {
    return response.status(422).json({
      message: 'Record date must use YYYY-MM-DD format',
    });
  }
  const date = new Date(`${recordDate}T00:00:00Z`);
  if (
    Number.isNaN(date.getTime()) ||
    date.toISOString().slice(0, 10) !== recordDate ||
    date > new Date()
  ) {
    return response.status(422).json({
      message: 'Record date must be valid and cannot be in the future',
    });
  }
  if (!allowedAppetites.includes(appetite)) {
    return response.status(422).json({
      message: 'Appetite must be Low, Normal, Good, or Excellent',
    });
  }
  if (!Number.isInteger(waterMl) || waterMl < 0 || waterMl > 10000) {
    return response.status(422).json({
      message: 'Water consumption must be between 0 and 10,000 ml',
    });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    await pool.execute(
      'INSERT INTO child_daily_nutrition (child_id, record_date, meals, appetite, water_ml, notes) VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE meals = VALUES(meals), appetite = VALUES(appetite), water_ml = VALUES(water_ml), notes = VALUES(notes)',
      [
        childId,
        recordDate,
        meals.join(', '),
        appetite,
        waterMl,
        notes || null,
      ],
    );
    return response.json({ message: 'Daily food and water record saved' });
  } catch (error) {
    console.error('Could not save nutrition record:', error);
    return response.status(500).json({
      message: 'Daily food and water record could not be saved',
    });
  }
});

app.get('/children/:id/symptoms', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [children] = await pool.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      return response.status(404).json({ message: 'Child profile not found' });
    }

    const [rows] = await pool.execute(
      'SELECT id, symptom, description, observation_details AS observationDetails, severity, notes, DATE_FORMAT(onset_at, "%Y-%m-%d %H:%i") AS onsetAt, duration_value AS durationValue, duration_unit AS durationUnit, status, DATE_FORMAT(recorded_at, "%Y-%m-%d %H:%i") AS recordedAt FROM child_symptoms WHERE child_id = ? ORDER BY recorded_at DESC, id DESC',
      [childId],
    );
    return response.json({ symptoms: rows });
  } catch (error) {
    console.error('Could not load symptom records:', error);
    return response.status(500).json({
      message: 'Symptom records could not be loaded',
    });
  }
});

app.post('/children/:id/symptoms', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const allowedSymptoms = ['Fever', 'Cough', 'Cold', 'Headache'];
  const allowedSeverities = ['Mild', 'Moderate', 'Severe'];
  const symptoms = Array.isArray(request.body.symptoms)
    ? [...new Set(request.body.symptoms.filter(
        (symptom) => typeof symptom === 'string',
      ))]
    : [];
  const severity =
    typeof request.body.severity === 'string'
      ? request.body.severity
      : '';
  const description =
    typeof request.body.description === 'string'
      ? request.body.description.trim().slice(0, 500)
      : '';
  const observationDetails =
    typeof request.body.observationDetails === 'string'
      ? request.body.observationDetails.trim().slice(0, 500)
      : '';
  const notes =
    typeof request.body.notes === 'string'
      ? request.body.notes.trim().slice(0, 500)
      : '';
  const durationValue = Number(request.body.durationValue);
  const durationUnit =
    typeof request.body.durationUnit === 'string'
      ? request.body.durationUnit
      : '';
  const status =
    typeof request.body.status === 'string'
      ? request.body.status
      : '';
  const onsetAtValue =
    typeof request.body.onsetAt === 'string'
      ? new Date(request.body.onsetAt)
      : new Date();
  if (
    Number.isNaN(onsetAtValue.getTime()) ||
    onsetAtValue > new Date()
  ) {
    return response.status(422).json({
      message: 'Symptom start date and time must be valid and cannot be in the future',
    });
  }
  const onsetAt =
    onsetAtValue.toISOString().slice(0, 19).replace('T', ' ');

  if (!symptoms.length || symptoms.some(
    (symptom) => !allowedSymptoms.includes(symptom),
  )) {
    return response.status(422).json({
      message: 'Select at least one valid symptom',
    });
  }
  if (!allowedSeverities.includes(severity)) {
    return response.status(422).json({
      message: 'Severity must be Mild, Moderate, or Severe',
    });
  }
  if (
    !Number.isInteger(durationValue) ||
    durationValue < 1 ||
    durationValue > 365
  ) {
    return response.status(422).json({
      message: 'Duration must be between 1 and 365',
    });
  }
  if (!['Hours', 'Days'].includes(durationUnit)) {
    return response.status(422).json({
      message: 'Duration unit must be Hours or Days',
    });
  }
  if (!['Active', 'Improving', 'Resolved'].includes(status)) {
    return response.status(422).json({
      message: 'Status must be Active, Improving, or Resolved',
    });
  }

  let connection;
  try {
    connection = await pool.getConnection();
    const [children] = await connection.execute(
      'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
      [childId, request.parentId],
    );
    if (!children.length) {
      connection.release();
      return response.status(404).json({ message: 'Child profile not found' });
    }

    await connection.beginTransaction();
    const inserted = [];
    for (const symptom of symptoms) {
      const [result] = await connection.execute(
        'INSERT INTO child_symptoms (child_id, symptom, description, observation_details, severity, notes, onset_at, duration_value, duration_unit, status, recorded_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())',
        [
          childId,
          symptom,
          description || null,
          observationDetails || null,
          severity,
          notes || null,
          onsetAt,
          durationValue,
          durationUnit,
          status,
        ],
      );
      inserted.push(result.insertId);
    }
    await connection.commit();
    connection.release();

    return response.status(201).json({
      message: 'Symptom record saved',
      symptomIds: inserted,
    });
  } catch (error) {
    if (connection) {
      try {
        await connection.rollback();
      } catch (_) {}
      connection.release();
    }
    console.error('Could not save symptom record:', error);
    return response.status(500).json({
      message: 'Symptom record could not be saved',
    });
  }
});

app.put(
  '/children/:childId/symptoms/:symptomId',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.childId);
    const symptomId = Number(request.params.symptomId);
    if (
      !Number.isInteger(childId) ||
      childId < 1 ||
      !Number.isInteger(symptomId) ||
      symptomId < 1
    ) {
      return response.status(400).json({ message: 'Invalid symptom record ID' });
    }

    const durationValue = Number(request.body.durationValue);
    const durationUnit =
      typeof request.body.durationUnit === 'string'
        ? request.body.durationUnit
        : '';
    const status =
      typeof request.body.status === 'string'
        ? request.body.status
        : '';

    if (
      !Number.isInteger(durationValue) ||
      durationValue < 1 ||
      durationValue > 365
    ) {
      return response.status(422).json({
        message: 'Duration must be between 1 and 365',
      });
    }
    if (!['Hours', 'Days'].includes(durationUnit)) {
      return response.status(422).json({
        message: 'Duration unit must be Hours or Days',
      });
    }
    if (!['Active', 'Improving', 'Resolved'].includes(status)) {
      return response.status(422).json({
        message: 'Status must be Active, Improving, or Resolved',
      });
    }

    try {
      const [result] = await pool.execute(
        'UPDATE child_symptoms cs JOIN children c ON c.id = cs.child_id SET cs.duration_value = ?, cs.duration_unit = ?, cs.status = ? WHERE cs.id = ? AND cs.child_id = ? AND c.parent_id = ?',
        [
          durationValue,
          durationUnit,
          status,
          symptomId,
          childId,
          request.parentId,
        ],
      );
      if (result.affectedRows === 0) {
        return response.status(404).json({
          message: 'Symptom record not found',
        });
      }
      return response.json({
        message: 'Symptom duration updated',
        durationValue,
        durationUnit,
        status,
      });
    } catch (error) {
      console.error('Could not update symptom duration:', error);
      return response.status(500).json({
        message: 'Symptom duration could not be updated',
      });
    }
  },
);

app.post('/children', authenticate, async (request, response) => {
  const validation = validateChild(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }

  const { name, age, gender, dateOfBirth } = validation.value;
  try {
    const [result] = await pool.execute(
      'INSERT INTO children (parent_id, name, age, gender, date_of_birth) VALUES (?, ?, ?, ?, ?)',
      [request.parentId, name, age, gender, dateOfBirth],
    );
    return response.status(201).json({
      child: { id: result.insertId, name, age, gender, dateOfBirth },
    });
  } catch (error) {
    console.error('Could not create child:', error);
    return response.status(500).json({
      message: 'Child profile could not be created',
    });
  }
});

app.put('/children/:id', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  const validation = validateChild(request.body);
  if (validation.message) {
    return response.status(422).json({ message: validation.message });
  }

  const { name, age, gender, dateOfBirth } = validation.value;
  try {
    const [result] = await pool.execute(
      'UPDATE children SET name = ?, age = ?, gender = ?, date_of_birth = ? WHERE id = ? AND parent_id = ?',
      [name, age, gender, dateOfBirth, childId, request.parentId],
    );
    if (result.affectedRows === 0) {
      return response.status(404).json({ message: 'Child profile not found' });
    }
    return response.json({
      child: { id: childId, name, age, gender, dateOfBirth },
    });
  } catch (error) {
    console.error('Could not update child:', error);
    return response.status(500).json({
      message: 'Child profile could not be updated',
    });
  }
});

app.delete('/children/:id', authenticate, async (request, response) => {
  const childId = Number(request.params.id);
  if (!Number.isInteger(childId) || childId < 1) {
    return response.status(400).json({ message: 'Invalid child profile ID' });
  }

  try {
    const [result] = await pool.execute(
      'DELETE FROM children WHERE id = ? AND parent_id = ?',
      [childId, request.parentId],
    );
    if (result.affectedRows === 0) {
      return response.status(404).json({ message: 'Child profile not found' });
    }
    return response.json({ message: 'Child profile deleted successfully' });
  } catch (error) {
    console.error('Could not delete child:', error);
    return response.status(500).json({
      message: 'Child profile could not be deleted',
    });
  }
});

app.get(
  '/children/:id/documents',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response.status(400).json({ message: 'Invalid child profile ID' });
    }

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response.status(404).json({ message: 'Child profile not found' });
      }
      const [rows] = await pool.execute(
        'SELECT id, document_name AS documentName, document_type AS documentType, original_filename AS originalFilename, mime_type AS mimeType, file_size AS fileSize, DATE_FORMAT(document_date, "%Y-%m-%d") AS documentDate, provider, notes, created_at AS createdAt FROM child_medical_documents WHERE child_id = ? ORDER BY created_at DESC',
        [childId],
      );
      return response.json({ documents: rows });
    } catch (error) {
      console.error('Could not load medical documents:', error);
      return response.status(500).json({
        message: 'Medical documents could not be loaded',
      });
    }
  },
);

app.post(
  '/children/:id/documents',
  authenticate,
  documentUpload.single('document'),
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response.status(400).json({ message: 'Invalid child profile ID' });
    }
    if (!request.file) {
      return response.status(400).json({ message: 'A PDF document is required' });
    }

    const documentName =
      typeof request.body.documentName === 'string'
        ? request.body.documentName.trim().slice(0, 255)
        : '';
    const documentType =
      typeof request.body.documentType === 'string'
        ? request.body.documentType
        : '';
    const documentDate =
      typeof request.body.documentDate === 'string'
        ? request.body.documentDate
        : null;
    const provider =
      typeof request.body.provider === 'string'
        ? request.body.provider.trim().slice(0, 150)
        : '';
    const notes =
      typeof request.body.notes === 'string'
        ? request.body.notes.trim().slice(0, 500)
        : '';

    if (documentName.length < 2) {
      return response.status(422).json({
        message: 'Document name is required',
      });
    }
    if (!['Prescription', 'Laboratory report', 'Other medical record'].includes(documentType)) {
      return response.status(422).json({
        message: 'Document type is invalid',
      });
    }
    if (documentDate) {
      if (
        !/^\d{4}-\d{2}-\d{2}$/.test(documentDate) ||
        documentDate > new Date().toISOString().slice(0, 10)
      ) {
        return response.status(422).json({
          message: 'Document date must be valid and cannot be in the future',
        });
      }
    }
    if (
      !request.file.buffer.subarray(0, 5).equals(Buffer.from('%PDF-'))
    ) {
      return response.status(422).json({
        message: 'The uploaded file is not a valid PDF',
      });
    }

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response.status(404).json({ message: 'Child profile not found' });
      }

      const storedFilename =
        `${childId}-${Date.now()}-${crypto.randomBytes(12).toString('hex')}.pdf`;
      const storedPath = path.join(documentUploadDirectory, storedFilename);
      await fs.promises.writeFile(storedPath, request.file.buffer, {
        mode: 0o600,
      });

      try {
        const [result] = await pool.execute(
          'INSERT INTO child_medical_documents (child_id, document_name, document_type, original_filename, stored_filename, mime_type, file_size, document_date, provider, notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            childId,
            documentName,
            documentType,
            path.basename(request.file.originalname).slice(0, 255),
            storedFilename,
            'application/pdf',
            request.file.size,
            documentDate,
            provider || null,
            notes || null,
          ],
        );
        return response.status(201).json({
          message: 'Document uploaded securely',
          documentId: result.insertId,
        });
      } catch (error) {
        await fs.promises.unlink(storedPath).catch(() => {});
        throw error;
      }
    } catch (error) {
      console.error('Could not upload medical document:', error);
      return response.status(500).json({
        message: 'Medical document could not be uploaded',
      });
    }
  },
);

app.get(
  '/children/:childId/documents/:documentId',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.childId);
    const documentId = Number(request.params.documentId);
    if (
      !Number.isInteger(childId) ||
      childId < 1 ||
      !Number.isInteger(documentId) ||
      documentId < 1
    ) {
      return response.status(400).json({ message: 'Invalid document ID' });
    }

    try {
      const [rows] = await pool.execute(
        'SELECT d.stored_filename AS storedFilename, d.original_filename AS originalFilename, d.mime_type AS mimeType, d.file_size AS fileSize FROM child_medical_documents d JOIN children c ON c.id = d.child_id WHERE d.id = ? AND d.child_id = ? AND c.parent_id = ? LIMIT 1',
        [documentId, childId, request.parentId],
      );
      if (!rows.length) {
        return response.status(404).json({ message: 'Document not found' });
      }
      const document = rows[0];
      const securePath = path.resolve(
        documentUploadDirectory,
        document.storedFilename,
      );
      if (
        path.dirname(securePath) !== path.resolve(documentUploadDirectory)
      ) {
        return response.status(404).json({ message: 'Document not found' });
      }

      response.setHeader('Content-Type', document.mimeType);
      response.setHeader(
        'Content-Disposition',
        `inline; filename="${document.originalFilename.replace(/["\r\n]/g, '_')}"`
      );
      response.setHeader('X-Content-Type-Options', 'nosniff');
      response.setHeader('Cache-Control', 'private, no-store');
      return response.sendFile(securePath);
    } catch (error) {
      console.error('Could not serve medical document:', error);
      return response.status(500).json({
        message: 'Medical document could not be opened',
      });
    }
  },
);

app.delete(
  '/children/:childId/documents/:documentId',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.childId);
    const documentId = Number(request.params.documentId);
    if (
      !Number.isInteger(childId) ||
      childId < 1 ||
      !Number.isInteger(documentId) ||
      documentId < 1
    ) {
      return response.status(400).json({ message: 'Invalid document ID' });
    }

    try {
      const [rows] = await pool.execute(
        'SELECT d.stored_filename AS storedFilename FROM child_medical_documents d JOIN children c ON c.id = d.child_id WHERE d.id = ? AND d.child_id = ? AND c.parent_id = ? LIMIT 1',
        [documentId, childId, request.parentId],
      );
      if (!rows.length) {
        return response.status(404).json({ message: 'Document not found' });
      }

      await pool.execute(
        'DELETE FROM child_medical_documents WHERE id = ? AND child_id = ?',
        [documentId, childId],
      );
      const securePath = path.resolve(
        documentUploadDirectory,
        rows[0].storedFilename,
      );
      if (path.dirname(securePath) === path.resolve(documentUploadDirectory)) {
        await fs.promises.unlink(securePath).catch(() => {});
      }
      return response.json({ message: 'Document deleted successfully' });
    } catch (error) {
      console.error('Could not delete medical document:', error);
      return response.status(500).json({
        message: 'Medical document could not be deleted',
      });
    }
  },
);

function validateAppointmentBody(body) {
  const doctorName =
    typeof body.doctorName === 'string'
      ? body.doctorName.trim().slice(0, 150)
      : '';
  const hospital =
    typeof body.hospital === 'string'
      ? body.hospital.trim().slice(0, 255)
      : '';
  const status =
    typeof body.status === 'string' ? body.status : 'Scheduled';
  const appointmentAtValue =
    typeof body.appointmentAt === 'string'
      ? new Date(body.appointmentAt)
      : null;

  if (doctorName.length < 2) {
    return { message: 'Doctor name is required' };
  }
  if (!hospital) {
    return { message: 'Hospital or clinic is required' };
  }
  if (
    !appointmentAtValue ||
    Number.isNaN(appointmentAtValue.getTime())
  ) {
    return { message: 'Appointment date and time are required' };
  }
  if (!['Scheduled', 'Completed', 'Cancelled'].includes(status)) {
    return { message: 'Appointment status is invalid' };
  }

  return {
    value: {
      doctorName,
      hospital,
      appointmentAt:
        appointmentAtValue.toISOString().slice(0, 19).replace('T', ' '),
      status,
    },
  };
}

app.get(
  '/children/:id/appointments',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response.status(400).json({ message: 'Invalid child profile ID' });
    }

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response.status(404).json({ message: 'Child profile not found' });
      }
      const [rows] = await pool.execute(
        'SELECT id, title AS doctorName, provider AS doctorNameExtra, location AS hospital, DATE_FORMAT(appointment_at, "%Y-%m-%d %H:%i") AS appointmentAt, status FROM child_appointments WHERE child_id = ? ORDER BY appointment_at ASC, id DESC',
        [childId],
      );
      const appointments = rows.map((row) => ({
        id: row.id,
        doctorName: row.doctorNameExtra || row.doctorName,
        hospital: row.hospital,
        appointmentAt: row.appointmentAt,
        status: row.status,
      }));
      return response.json({ appointments });
    } catch (error) {
      console.error('Could not load appointments:', error);
      return response.status(500).json({
        message: 'Appointments could not be loaded',
      });
    }
  },
);

app.post(
  '/children/:id/appointments',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.id);
    if (!Number.isInteger(childId) || childId < 1) {
      return response.status(400).json({ message: 'Invalid child profile ID' });
    }
    const validation = validateAppointmentBody(request.body);
    if (validation.message) {
      return response.status(422).json({ message: validation.message });
    }
    const value = validation.value;

    try {
      const [children] = await pool.execute(
        'SELECT id FROM children WHERE id = ? AND parent_id = ? LIMIT 1',
        [childId, request.parentId],
      );
      if (!children.length) {
        return response.status(404).json({ message: 'Child profile not found' });
      }
      const [result] = await pool.execute(
        'INSERT INTO child_appointments (child_id, title, provider, appointment_at, location, status) VALUES (?, ?, ?, ?, ?, ?)',
        [
          childId,
          value.doctorName,
          value.doctorName,
          value.appointmentAt,
          value.hospital,
          value.status,
        ],
      );
      return response.status(201).json({
        message: 'Appointment added',
        appointmentId: result.insertId,
      });
    } catch (error) {
      console.error('Could not add appointment:', error);
      return response.status(500).json({
        message: 'Appointment could not be added',
      });
    }
  },
);

app.put(
  '/children/:childId/appointments/:appointmentId',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.childId);
    const appointmentId = Number(request.params.appointmentId);
    if (
      !Number.isInteger(childId) ||
      childId < 1 ||
      !Number.isInteger(appointmentId) ||
      appointmentId < 1
    ) {
      return response.status(400).json({ message: 'Invalid appointment ID' });
    }
    const validation = validateAppointmentBody(request.body);
    if (validation.message) {
      return response.status(422).json({ message: validation.message });
    }
    const value = validation.value;

    try {
      const [result] = await pool.execute(
        'UPDATE child_appointments ca JOIN children c ON c.id = ca.child_id SET ca.title = ?, ca.provider = ?, ca.appointment_at = ?, ca.location = ?, ca.status = ? WHERE ca.id = ? AND ca.child_id = ? AND c.parent_id = ?',
        [
          value.doctorName,
          value.doctorName,
          value.appointmentAt,
          value.hospital,
          value.status,
          appointmentId,
          childId,
          request.parentId,
        ],
      );
      if (result.affectedRows === 0) {
        return response.status(404).json({
          message: 'Appointment not found',
        });
      }
      return response.json({ message: 'Appointment updated' });
    } catch (error) {
      console.error('Could not update appointment:', error);
      return response.status(500).json({
        message: 'Appointment could not be updated',
      });
    }
  },
);

app.delete(
  '/children/:childId/appointments/:appointmentId',
  authenticate,
  async (request, response) => {
    const childId = Number(request.params.childId);
    const appointmentId = Number(request.params.appointmentId);
    if (
      !Number.isInteger(childId) ||
      childId < 1 ||
      !Number.isInteger(appointmentId) ||
      appointmentId < 1
    ) {
      return response.status(400).json({ message: 'Invalid appointment ID' });
    }

    try {
      const [result] = await pool.execute(
        'DELETE ca FROM child_appointments ca JOIN children c ON c.id = ca.child_id WHERE ca.id = ? AND ca.child_id = ? AND c.parent_id = ?',
        [appointmentId, childId, request.parentId],
      );
      if (result.affectedRows === 0) {
        return response.status(404).json({
          message: 'Appointment not found',
        });
      }
      return response.json({ message: 'Appointment deleted successfully' });
    } catch (error) {
      console.error('Could not delete appointment:', error);
      return response.status(500).json({
        message: 'Appointment could not be deleted',
      });
    }
  },
);

app.use((error, _request, response, _next) => {
  if (error instanceof multer.MulterError) {
    if (error.code === 'LIMIT_FILE_SIZE') {
      return response.status(413).json({
        message: 'PDF must be smaller than 10 MB',
      });
    }
    return response.status(400).json({
      message: 'Could not process the uploaded document',
    });
  }
  if (error instanceof Error && error.message === 'Only PDF documents are allowed') {
    return response.status(422).json({
      message: 'Only PDF documents are allowed',
    });
  }
  console.error('Unhandled API error:', error);
  return response.status(500).json({
    message: 'The request could not be completed',
  });
});

validateConfig();

app.listen(port, () => {
  console.log(`Little Lights auth API listening on port ${port}`);
});
