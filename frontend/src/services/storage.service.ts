import { authService } from './auth.service';
import { fetchWithRetry } from '@/src/lib/fetch-with-retry';
import { unwrapApiResponse } from '@/src/lib/api-utils';
import { compressImage, MAX_UPLOAD_BYTES } from '@/src/lib/image-compress';
export interface UserFile {
    id: string;
    original_name: string;
    file_url: string;
    mime_type: string;
    size_kb: number;
    created_at: string;
}
class StorageService {
    private readonly API_URL = '/api/storage';
    async getMyFiles(): Promise<UserFile[]> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/my-files`, {
                headers: { 'Authorization': `Bearer ${token}` }
            });
            if (!response.ok)
                throw new Error('Không thể tải danh sách tập tin');
            const data = await response.json();
            return Array.isArray(data?.data) ? data.data : Array.isArray(data) ? data : [];
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async uploadFile(file: File): Promise<UserFile> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập để tải lên');
        // Nén tại trình duyệt trước khi gửi: ảnh điện thoại 3–12 MB vượt giới
        // hạn ~4.5 MB của Vercel Functions, nên nếu để nguyên sẽ 413 dù backend
        // cho phép 10 MB. Không nén được (PDF/GIF/ảnh nhỏ) thì giữ nguyên file.
        const prepared = await compressImage(file);
        if (prepared.size > MAX_UPLOAD_BYTES) {
            const mb = (prepared.size / (1024 * 1024)).toFixed(1);
            throw new Error(
                `Tập tin sau khi nén vẫn còn ${mb} MB (tối đa 4 MB). ` +
                'Ảnh sẽ tự nén, còn PDF/tài liệu bạn cần giảm dung lượng trước khi tải lên.',
            );
        }
        const formData = new FormData();
        formData.append('file', prepared);
        try {
            const response = await fetchWithRetry(`${this.API_URL}/upload`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${token}`
                },
                body: formData,
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Tải lên thất bại');
            const raw = unwrapApiResponse<Record<string, any>>(data);
            return {
                id: raw.id || raw.fileName,
                original_name: raw.original_name || file.name,
                file_url: raw.file_url || raw.url,
                mime_type: raw.mime_type || file.type,
                size_kb: raw.size_kb || 0,
                created_at: raw.created_at || new Date().toISOString(),
            };
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async deleteFile(id: string): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/${id}`, {
                method: 'DELETE',
                headers: { 'Authorization': `Bearer ${token}` }
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Xóa tập tin thất bại');
            return data;
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
}
export const storageService = new StorageService();
