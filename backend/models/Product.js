const mongoose = require('mongoose');

const variantSchema = new mongoose.Schema({
  name: { type: String, required: true },
  price: { type: Number, required: true },
}, { _id: false });

const addonSchema = new mongoose.Schema({
  name: { type: String, required: true },
  price: { type: Number, required: true },
}, { _id: false });

const recipeUsageSchema = new mongoose.Schema({
  masterInventoryId: { type: mongoose.Schema.Types.ObjectId, ref: 'MasterInventory', required: true },
  quantityPerServing: { type: Number, required: true },
}, { _id: false });

const productSchema = new mongoose.Schema({
  name: { type: String, required: true },
  category: { type: String, required: true }, // e.g., 'Kerala Specials', 'Biryani & Rice', 'Curries'
  price: { type: Number, required: true },
  type: { type: String, enum: ['kitchen'], default: 'kitchen', required: true },
  isVeg: { type: Boolean, default: false },
  masterInventoryId: { type: mongoose.Schema.Types.ObjectId, ref: 'MasterInventory' },
  deductionPerUnit: { type: Number, default: 1 },
  variants: { type: [variantSchema], default: [] },
  addons: { type: [addonSchema], default: [] },
  recipe: { type: [recipeUsageSchema], default: [] },
}, { timestamps: true });

module.exports = mongoose.model('Product', productSchema);
