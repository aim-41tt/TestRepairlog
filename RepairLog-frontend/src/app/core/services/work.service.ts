import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable } from 'rxjs';
import { API_URL } from '../tokens/api-url.token';
import { CreateWorkRequest, UpdateWorkRequest, AddPartRequest, WorkItem } from '../models/work.models';

@Injectable({ providedIn: 'root' })
export class WorkService {
  private http = inject(HttpClient);
  private base = `${inject(API_URL)}/technician`;

  create(req: CreateWorkRequest): Observable<WorkItem> {
    return this.http.post<WorkItem>(`${this.base}/works`, req);
  }

  update(workId: number, req: UpdateWorkRequest): Observable<{ message: string }> {
    return this.http.put<{ message: string }>(`${this.base}/works/${workId}`, req);
  }

  addPart(receiptId: number, req: AddPartRequest): Observable<{ message: string }> {
    return this.http.post<{ message: string }>(`${this.base}/receipts/${receiptId}/parts`, req);
  }
}