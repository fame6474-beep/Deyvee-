const mongoose = require('mongoose');

const masterInventorySchema = new mongoose.Schema({
  name: { type: String, required: true },
  stockLeft: { type: Number, required: true },
  unit: {
    type: String,
    enum: ['pcs', 'portions', 'kg', 'gm', 'ltr', 'ml'],
    default: 'pcs',
    required: true,
  },
  reorderThreshold: { type: Number, required: true },
  costPerUnit: { type: Number, default: 0 },
}, { timestamps: true });

module.exports = mongoose.model('MasterInventory', masterInventorySchema);
