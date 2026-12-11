// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { authService } from './auth.service';
import { fetchWithRetry } from '@/src/lib/fetch-with-retry';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export interface StemLab {
    id: string;
    name: string;
    description: string;
    location: any;
    address: string;
    contact_email: string;
    equipment: string[];
    status: string;
    created_at: string;
}
export interface StemBooking {
    id: string;
    receiptCode: string;
    labId: string;
    labName: string | null;
    userId?: string;
    equipmentName: string;
    startTime: string;
    endTime: string;
    status: string;
    note?: string | null;
    createdAt?: string;
}
class StemService {
    private readonly API_URL = '/api/stem';
    async getLabs(): Promise<StemLab[]> {
        try {
            const response = await fetchWithRetry(`${this.API_URL}/labs`);
            if (!response.ok)
                throw new Error('Không thể tải danh sách STEM Labs');
            return unwrapApiResponse<any>(await response.json());
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async bookEquipment(labId: string, equipmentName: string, startTime: string, endTime: string, note?: string): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập để đặt mượn thiết bị');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/labs/${labId}/book`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${token}`,
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({ equipmentName, startTime, endTime, note }),
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Đặt thiết bị thất bại');
            return unwrapApiResponse<any>(data);
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async getMyBookings(): Promise<StemBooking[]> {
        const token = authService.getAccessToken();
        if (!token)
            return [];
        try {
            const response = await fetchWithRetry(`${this.API_URL}/bookings/me`, {
                headers: { 'Authorization': `Bearer ${token}` },
            });
            if (!response.ok) {
                const err = await response.json().catch(() => ({}));
                throw new Error(err?.message || 'Không thể tải lịch đặt thiết bị');
            }
            const data: any = unwrapApiResponse<any>(await response.json());
            const items = data?.bookings ?? data?.items ?? data ?? [];
            return Array.isArray(items) ? items : [];
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async updateBookingStatus(id: string, status: string): Promise<StemBooking> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập để cập nhật lịch đặt');
        const response = await fetchWithRetry(`${this.API_URL}/bookings/${id}/status`, {
            method: 'PATCH',
            headers: {
                'Authorization': `Bearer ${token}`,
                'Content-Type': 'application/json',
            },
            body: JSON.stringify({ status }),
        });
        const data = await response.json().catch(() => ({}));
        if (!response.ok)
            throw new Error(data.message || 'Không thể cập nhật trạng thái lịch đặt');
        return unwrapApiResponse<StemBooking>(data);
    }
}
export const stemService = new StemService();
