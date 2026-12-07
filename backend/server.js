require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/db');

const orderRoutes = require('./routes/orderRoutes');

const app = express();

// Connect to database
connectDB();

// Middleware
const allowedOrigins = (process.env.ALLOWED_ORIGINS || 'http://localhost:8081,https://deyvee-hotel-pos.web.app,https://deyvee-hotel-pos.firebaseapp.com')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

app.use(cors({
  origin: (origin, cb) => {
    if (!origin || allowedOrigins.includes(origin)) {
      return cb(null, true);
    }
    return cb(new Error('Origin not allowed by CORS'));
  },
}));
app.use(express.json({ limit: '100kb' }));

// Routes
app.use('/api/orders', orderRoutes);

app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', message: 'Deyvee Hotel Restaurant Backend is running' });
});

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});
