const MasterInventory = require('../models/MasterInventory');
const Product = require('../models/Product');

/**
 * Deducts raw ingredient / master inventory based on the items in the order.
 * Supports both legacy single `masterInventoryId` and recipe-level raw materials array.
 */
const deductInventoryForOrder = async (orderItems) => {
  const errors = [];

  const applyDeduction = async (masterInvId, amount, productLabel) => {
    const masterInv = await MasterInventory.findById(masterInvId);
    if (!masterInv) {
      errors.push(`Master inventory not found for: ${productLabel}`);
      return;
    }
    if (masterInv.stockLeft < amount) {
      errors.push(
        `Insufficient stock for ${masterInv.name}. Required: ${amount} ${masterInv.unit}, Available: ${masterInv.stockLeft} ${masterInv.unit}`,
      );
    }
    masterInv.stockLeft = Number(Math.max(0, masterInv.stockLeft - amount).toFixed(3));
    await masterInv.save();
  };

  for (const item of orderItems) {
    try {
      const product = await Product.findById(item.productId);
      if (!product) {
        errors.push(`Product not found for ID: ${item.productId}`);
        continue;
      }

      if (Array.isArray(product.recipe) && product.recipe.length > 0) {
        for (const usage of product.recipe) {
          const totalUsage = (usage.quantityPerServing || 0) * (item.quantity || 1);
          if (totalUsage > 0 && usage.masterInventoryId) {
            await applyDeduction(usage.masterInventoryId, totalUsage, product.name);
          }
        }
      } else if (product.masterInventoryId) {
        const deductionPerUnit = product.deductionPerUnit || 1;
        const totalDeduction = deductionPerUnit * (item.quantity || 1);
        await applyDeduction(product.masterInventoryId, totalDeduction, product.name);
      }
    } catch (err) {
      errors.push(`Error processing inventory for ${item.productId}: ${err.message}`);
    }
  }

  if (errors.length > 0) {
    console.error('Inventory deduction issues:', errors);
    return { success: false, errors };
  }

  return { success: true };
};

module.exports = {
  deductInventoryForOrder,
};
