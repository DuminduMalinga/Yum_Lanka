// The steps an order goes through. Names match the app's order status values.
import { OrderError } from './pricing.js';

export const ACTIVE = ['placed', 'preparing', 'onTheWay'];

/** What each status may become next: one step forward, or cancelled. */
export const TRANSITIONS = {
  placed: ['preparing', 'cancelled'],
  preparing: ['onTheWay', 'cancelled'],
  onTheWay: ['delivered', 'cancelled'],
  delivered: [],
  cancelled: [],
};

/** Throws unless [order] may move to [to]. An unpaid online order can only be cancelled. */
export function checkTransition(order, to) {
  if (!Object.hasOwn(TRANSITIONS, order.status)) throw new OrderError('This order is in an unknown state', 409);
  if (!TRANSITIONS[order.status].includes(to)) {
    throw new OrderError(`An order that is ${order.status} can't become ${to}`, 409);
  }
  if (to !== 'cancelled' && order.paymentMethod === 'online' && order.paymentStatus !== 'paid') {
    throw new OrderError('This order is waiting for its online payment', 409);
  }
}
