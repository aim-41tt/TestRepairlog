import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { DecimalPipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { PageLayoutComponent } from '../../../shared/components/page-layout/page-layout.component';
import { OrderService } from '../../../core/services/order.service';
import { ReceiptService } from '../../../core/services/receipt.service';
import { PaymentService } from '../../../core/services/payment.service';
import { ReferenceService } from '../../../core/services/reference.service';
import { ToastService } from '../../../core/services/toast.service';
import { Order } from '../../../core/models/order.models';
import { Receipt } from '../../../core/models/receipt.models';
import { DiscountType, TaxRate } from '../../../core/models/reference.models';

@Component({
  selector: 'app-payments',
  standalone: true,
  imports: [PageLayoutComponent, ReactiveFormsModule, RouterLink, DecimalPipe],
  templateUrl: './payments.component.html',
  styleUrl: './payments.component.scss'
})
export class PaymentsComponent implements OnInit {
  private orderService = inject(OrderService);
  private receiptService = inject(ReceiptService);
  private paymentService = inject(PaymentService);
  private referenceService = inject(ReferenceService);
  private toast = inject(ToastService);
  private fb = inject(FormBuilder);

  searchQuery = signal('');
  order = signal<Order | null>(null);
  receipt = signal<Receipt | null>(null);
  showPayForm = signal(false);
  /** B-04: prevents double-submit while request is in flight */
  submitting = signal(false);

  // ── Справочники налогов и скидок ──────────────────────────────────────
  taxRates = signal<TaxRate[]>([]);
  discountTypes = signal<DiscountType[]>([]);

  /** Текущий выбор в селектах (null = без налога/скидки). */
  selectedTaxRateId = signal<number | null>(null);
  selectedDiscountTypeId = signal<number | null>(null);

  /** Флаг «применения» — PATCH в процессе отправки. */
  applyingFinancials = signal(false);

  payForm = this.fb.nonNullable.group({
    paidAmount: [0, [Validators.required, Validators.min(0.01)]],
    paymentMethod: ['CASH', Validators.required],
    transactionId: ['']
  });

  /** Объект выбранной налоговой ставки (для preview). */
  selectedTaxRate = computed<TaxRate | null>(() => {
    const id = this.selectedTaxRateId();
    return id == null ? null : this.taxRates().find(t => t.id === id) ?? null;
  });

  /** Объект выбранной скидки (для preview). */
  selectedDiscountType = computed<DiscountType | null>(() => {
    const id = this.selectedDiscountTypeId();
    return id == null ? null : this.discountTypes().find(d => d.id === id) ?? null;
  });

  /**
   * Превью пересчёта сумм на основе текущего выбора (без обращения к серверу).
   * Логика зеркалит PL/pgSQL функцию recalc_receipt_total:
   *   discount = percent ? subtotal * percent / 100 : fixedAmount
   *   tax = (subtotal - discount) * taxPercent / 100
   *   total = (subtotal - discount) + tax
   */
  preview = computed(() => {
    const r = this.receipt();
    if (!r) return null;
    const subtotal = Number(r.subtotal) || 0;

    const dt = this.selectedDiscountType();
    let discount = 0;
    if (dt) {
      if (dt.percent != null && dt.percent > 0) {
        discount = +(subtotal * dt.percent / 100).toFixed(2);
      } else if (dt.fixedAmount != null && dt.fixedAmount > 0) {
        discount = Math.min(+dt.fixedAmount, subtotal);
      }
    }

    const tr = this.selectedTaxRate();
    const taxBase = subtotal - discount;
    const tax = tr && tr.percent != null
      ? +(taxBase * tr.percent / 100).toFixed(2)
      : 0;

    const total = +(taxBase + tax).toFixed(2);
    return { subtotal, discount, tax, total };
  });

  /** Есть ли несохранённые изменения (preview отличается от persisted). */
  hasUnsavedFinancials = computed<boolean>(() => {
    const r = this.receipt();
    if (!r) return false;
    return this.selectedTaxRateId() !== r.taxRateId
      || this.selectedDiscountTypeId() !== r.discountTypeId;
  });

  ngOnInit(): void {
    this.referenceService.getTaxRates().subscribe({
      next: list => this.taxRates.set(list),
      error: () => this.toast.error('Не удалось загрузить справочник налогов')
    });
    this.referenceService.getDiscountTypes().subscribe({
      next: list => this.discountTypes.set(list),
      error: () => this.toast.error('Не удалось загрузить справочник скидок')
    });
  }

  /** Returns true when paymentMethod requires a transaction reference (CARD/TRANSFER). */
  needsTransactionId = (): boolean => {
    const m = this.payForm.get('paymentMethod')?.value;
    return m === 'CARD' || m === 'TRANSFER';
  };

  search(): void {
    const q = this.searchQuery();
    if (!q.trim()) return;
    this.order.set(null);
    this.receipt.set(null);
    this.orderService.searchByNumber(q).subscribe({
      next: orders => {
        if (orders.length) {
          this.order.set(orders[0]);
          this.receiptService.getByOrder(orders[0].id, 'receptionist').subscribe({
            next: r => {
              this.receipt.set(r);
              // Синхронизируем локальный выбор с persisted-значениями чека
              this.selectedTaxRateId.set(r.taxRateId ?? null);
              this.selectedDiscountTypeId.set(r.discountTypeId ?? null);
            },
            error: () => this.receipt.set(null)
          });
        }
      },
      error: () => { this.order.set(null); this.receipt.set(null); }
    });
  }

  /**
   * Применить выбранные налог/скидку к чеку через PATCH-запрос.
   * После успешного ответа — перезагружаем чек, чтобы получить актуальные суммы из БД.
   */
  applyFinancials(): void {
    const r = this.receipt();
    if (!r || this.applyingFinancials()) return;
    if (r.locked) {
      this.toast.warning('Чек заблокирован после начала оплаты — изменить налог/скидку нельзя');
      return;
    }
    this.applyingFinancials.set(true);
    this.receiptService
      .updateFinancials(r.id, this.selectedTaxRateId(), this.selectedDiscountTypeId())
      .subscribe({
        next: updated => {
          this.receipt.set(updated);
          this.selectedTaxRateId.set(updated.taxRateId ?? null);
          this.selectedDiscountTypeId.set(updated.discountTypeId ?? null);
          this.applyingFinancials.set(false);
          this.toast.success('Налог и скидка обновлены');
        },
        error: err => {
          this.applyingFinancials.set(false);
          this.toast.error(err?.error?.message ?? 'Не удалось применить налог/скидку');
        }
      });
  }

  /** Сбросить выбор и сразу применить (отправить null-значения). */
  resetFinancials(): void {
    this.selectedTaxRateId.set(null);
    this.selectedDiscountTypeId.set(null);
    this.applyFinancials();
  }

  processPayment(): void {
    // B-04: guard against double-click / duplicate submissions
    if (this.payForm.invalid || !this.receipt() || this.submitting()) return;
    if (this.hasUnsavedFinancials()) {
      this.toast.warning('Сначала нажмите «Применить» для сохранения налога/скидки');
      return;
    }
    this.submitting.set(true);
    const v = this.payForm.getRawValue();
    this.paymentService.createPayment({
      receiptId: this.receipt()!.id,
      paidAmount: v.paidAmount,
      paymentMethod: v.paymentMethod,
      transactionId: v.transactionId || undefined
    }).subscribe({
      next: () => {
        this.toast.success('Оплата принята');
        this.showPayForm.set(false);
        this.submitting.set(false);
        this.search();
      },
      error: (err) => {
        this.submitting.set(false);
        this.toast.error(err?.error?.message ?? 'Ошибка приёма оплаты');
      }
    });
  }
  
  // B-06: badge CSS class with null-safe fallback
  paymentStatusBadge(s: string | null | undefined): string {
    if (!s || s === 'UNPAID') return 'badge--muted';
    if (s === 'FULLY_PAID') return 'badge--success';
    if (s === 'PARTIALLY_PAID') return 'badge--warning';
    if (s === 'REFUNDED') return 'badge--info';
    return 'badge--muted';
  }

  // B-06: label with null-safe fallback
  paymentStatusLabel(s: string | null | undefined): string {
    if (!s) return 'Не оплачено';
    const m: Record<string, string> = {
      UNPAID: 'Не оплачено',
      PARTIALLY_PAID: 'Частично оплачено',
      FULLY_PAID: 'Оплачено',
      REFUNDED: 'Возврат'
    };
    return m[s] ?? s;
  }
}
