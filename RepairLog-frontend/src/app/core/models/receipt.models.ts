import { WorkItem, WorkItemPart } from './work.models';
import { Payment } from './payment.models';

export interface Receipt {
  id: number;
  repairOrderId: number;
  orderNumber: string;
  subtotal: number;
  discountAmount: number;
  taxAmount: number;
  totalAmount: number;
  paymentStatus: string;
  locked: boolean;
  createdAt: string;

  /** ID применённой налоговой ставки (null — налог не применён). */
  taxRateId: number | null;
  taxRateName: string | null;
  taxPercent: number | null;

  /** ID применённого типа скидки (null — скидка не применена). */
  discountTypeId: number | null;
  discountTypeName: string | null;
  discountPercent: number | null;
  discountFixedAmount: number | null;

  works: WorkItem[];
  payments: Payment[];
  parts?: WorkItemPart[];
}