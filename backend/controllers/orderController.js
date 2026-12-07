const Order = require('../models/Order');
const KOT = require('../models/KOT');
const { deductInventoryForOrder } = require('../services/inventoryService');

const createOrder = async (req, res) => {
  try {
    const {
      tableId,
      items,
      subtotal,
      discountAmount = 0,
      discountLabel = '',
      taxes,
      total,
      paymentMethod,
      status = 'open',
      customerName = '',
      customerPhone = '',
      loyaltyPointsRedeemed = 0,
      loyaltyPointsEarned = 0,
      waiterName = 'Staff',
      orderSource = 'Dine-In',
    } = req.body;

    if (!items || items.length === 0) {
      return res.status(400).json({ success: false, message: 'No items provided' });
    }

    const order = new Order({
      tableId,
      items,
      status,
      subtotal,
      discountAmount,
      discountLabel,
      taxes,
      total,
      paymentMethod,
      customerName,
      customerPhone,
      loyaltyPointsRedeemed,
      loyaltyPointsEarned,
      waiterName,
      orderSource,
    });

    await order.save();

    const inventoryResult = await deductInventoryForOrder(items);

    const kitchenKOT = new KOT({
      orderId: order._id,
      tableId,
      destination: 'KITCHEN',
      waiterName,
      orderSource,
      items: items.map((i) => ({
        productId: i.productId,
        name: i.name,
        quantity: i.quantity,
        cookingNote: i.cookingNote || '',
      })),
    });
    await kitchenKOT.save();

    res.status(201).json({
      success: true,
      order,
      kot: kitchenKOT,
      inventoryDeducted: inventoryResult.success,
      inventoryErrors: inventoryResult.errors || [],
    });
  } catch (error) {
    res.status(500).json({ success: false, message: error.message });
  }
};

module.exports = {
  createOrder,
};
