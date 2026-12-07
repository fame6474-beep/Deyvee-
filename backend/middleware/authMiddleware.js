const crypto = require('crypto');

const requireApiAuth = (req, res, next) => {
  const configuredSecret = (process.env.POS_API_SECRET || '').trim();
  if (!configuredSecret) {
    return res.status(503).json({
      success: false,
      message: 'Server API secret not configured; access denied.',
    });
  }

  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    return res.status(401).json({
      success: false,
      message: 'Authentication token required.',
    });
  }

  const provided = authHeader.slice(7).trim();
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(configuredSecret, 'utf8');
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return res.status(401).json({
      success: false,
      message: 'Invalid authentication token.',
    });
  }

  return next();
};

module.exports = { requireApiAuth };
