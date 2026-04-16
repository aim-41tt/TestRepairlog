export interface WorkItemPart {
  id: number;
  inventoryItemId: number;
  itemName: string;
  quantity: number;
  price: number;
  workId?: number;
  workDescription?: string;
}

export interface WorkItem {
  id: number;
  description: string;
  price: number;
  employeeName?: string;
  completedAt?: string;
  parts?: WorkItemPart[];
}

export interface CreateWorkRequest {
  receiptId: number;
  description: string;
  price: number;
}

export interface UpdateWorkRequest {
  description: string;
  price: number;
}

export interface AddPartRequest {
  inventoryItemId: number;
  quantity: number;
  price: number;
  workId?: number;
}