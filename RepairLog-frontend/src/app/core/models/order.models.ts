export interface Order {
  id: number;
  orderNumber: string;
  clientId: number;
  clientFullName: string;
  clientPhone: string;
  deviceId: number;
  deviceDescription: string;
  acceptedByName: string;
  assignedMasterName?: string;
  assignedMasterId?: number;
  currentStatusName: string;
  currentStatusId: number;
  /** Machine-readable status code, e.g. 'READY', 'ISSUED', 'CANCELLED' */
  currentStatusCode: string;
  priorityName: string;
  clientComplaint?: string;
  externalCondition?: string;
  warrantyRepair: boolean;
  estimatedCompletionDate?: string;
  actualCompletionDate?: string;
  /** Сумма чека. Может быть null, если чек ещё не создан или DTO не обогащено. */
  totalAmount: number | null;
  /**
   * Статус оплаты чека. Заполняется бэкендом из связанного Receipt.
   * null — чек не создан или DTO не обогащено (считается как UNPAID в UI).
   */
  paymentStatus: 'UNPAID' | 'PARTIALLY_PAID' | 'FULLY_PAID' | 'REFUNDED' | null;
  createdAt: string;
}

export interface CreateOrderRequest {
  clientId: number;
  deviceId: number;
  priorityId?: number;
  clientComplaint?: string;
  externalCondition?: string;
  warrantyRepair?: boolean;
  estimatedCompletionDate?: string;
}

export interface UpdateOrderStatusRequest {
  statusId: number;
  comment?: string;
}

export interface StatusHistoryEntry {
  id: number;
  statusName: string;
  changedByName: string;
  changedAt: string;
  comment?: string;
}
