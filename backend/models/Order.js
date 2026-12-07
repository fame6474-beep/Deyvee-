const mongoose = require('mongoose');

const orderItemSchema = new mongoose.Schema({
  productId: { type: mongoose.Schema.Types.ObjectId, ref: 'Product', required: true },
  name: { type: String, required: true },
  variant: { type: String, default: '' },
  addons: { type: [String], default: [] },
  cookingNote: { type: String, default: '' },
  price: { type: Number, required: true },
  quantity: { type: Number, required: true, default: 1 },
  type: { type: String, enum: ['kitchen'], default: 'kitchen', required: true },
});

const orderSchema = new mongoose.Schema({
  tableId: { type: String, required: true }, // dining table or takeaway
  items: [orderItemSchema],
  status: { type: String, enum: ['open', 'closed', 'cancelled'], default: 'open' },
  subtotal: { type: Number, required: true, default: 0 },
  discountAmount: { type: Number, default: 0 },
  discountLabel: { type: String, default: '' },
  taxes: { type: Number, required: true, default: 0 },
  total: { type: Number, required: true, default: 0 },
  paymentMethod: { type: String, enum: ['cash', 'card', 'upi', 'split', 'Pending', null], default: null },
  customerName: { type: String, default: '' },
  customerPhone: { type: String, default: '' },
  loyaltyPointsRedeemed: { type: Number, default: 0 },
  loyaltyPointsEarned: { type: Number, default: 0 },
  waiterName: { type: String, default: 'Staff' },
  orderSource: { type: String, enum: ['Dine-In', 'Takeaway', 'QR Self-Order'], default: 'Dine-In' },
}, { timestamps: true });

module.exports = mongoose.model('Order', orderSchema);
