require('dotenv').config();

const crypto = require('crypto');
const express = require('express');
const helmet = require('helmet');
const cors = require('cors');
const rateLimit = require('express-rate-limit');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const mysql = require('mysql2/promise');

const app = express();
const port = Number(process.env.PORT || 3000);

app.disable('x-powered-by');
app.use(helmet());
app.use(express.json({ limit: '16kb' }));
app.use(
  cors({
    origin: process.env.CORS_ORIGIN || false,
    methods: ['GET', 'POST'],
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

app.get('/health', (_request, response) => {
  response.json({ status: 'ok' });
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

validateConfig();

app.listen(port, () => {
  console.log(`Little Lights auth API listening on port ${port}`);
});
