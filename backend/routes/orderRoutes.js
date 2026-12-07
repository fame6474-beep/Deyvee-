const express = require('express');
const router = express.Router();
const { createOrder } = require('../controllers/orderController');
const { requireApiAuth } = require('../middleware/authMiddleware');

router.post('/', requireApiAuth, createOrder);

module.exports = router;
