const mongoose = require('mongoose');

const kotItemSchema = new mongoose.Schema({
  productId: { type: mongoose.Schema.Types.ObjectId, ref: 'Product', required: true },
  name: { type: String, required: true },
  quantity: { type: Number, required: true },
  cookingNote: { type: String, default: '' },
  status: { type: String, enum: ['pending', 'preparing', 'ready', 'completed'], default: 'pending' },
});

const kotSchema = new mongoose.Schema({
  orderId: { type: mongoose.Schema.Types.ObjectId, ref: 'Order', required: true },
  tableId: { type: String, required: true },
  destination: { type: String, enum: ['KITCHEN'], default: 'KITCHEN', required: true },
  waiterName: { type: String, default: 'Staff' },
  orderSource: { type: String, enum: ['Dine-In', 'Takeaway', 'QR Self-Order'], default: 'Dine-In' },
  items: [kotItemSchema],
  status: { type: String, enum: ['pending', 'preparing', 'ready', 'completed'], default: 'pending' },
}, { timestamps: true });

module.exports = mongoose.model('KOT', kotSchema);
