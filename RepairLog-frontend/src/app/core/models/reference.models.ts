export interface NamedRef {
  id: number;
  name: string;
}

export type DeviceType = NamedRef;
export type Brand = NamedRef;
export type DeviceModel = NamedRef;
export type RepairStatus = NamedRef;
export type DegreeWear = NamedRef;

export interface Priority {
  id: number;
  name: string;
  sortOrder: number;
  colorHex: string;
}

export interface TaxRate {
  id: number;
  name: string;
  percent: number;
}

export interface DiscountType {
  id: number;
  name: string;
  /** Процент скидки (0..100) — заполнено только для процентных скидок. */
  percent: number | null;
  /** Фиксированная сумма скидки — заполнено только для фиксированных скидок. */
  fixedAmount: number | null;
}