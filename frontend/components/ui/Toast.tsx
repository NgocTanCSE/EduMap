// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect, useState } from 'react';
import { X, CheckCircle, AlertCircle, AlertTriangle, Info } from 'lucide-react';
export interface ToastMessage {
    id: string;
    type: 'success' | 'error' | 'warning' | 'info';
    title: string;
    message?: string;
    duration?: number;
}
interface ToastProps {
    toast: ToastMessage;
    onDismiss: (id: string) => void;
}
export default function Toast({ toast, onDismiss }: ToastProps) {
    const [isExiting, setIsExiting] = useState(false);
    useEffect(() => {
        const timer = setTimeout(() => {
            setIsExiting(true);
            setTimeout(() => onDismiss(toast.id), 300);
        }, toast.duration || 5000);
        return () => clearTimeout(timer);
    }, [toast.id, toast.duration, onDismiss]);
    const icons = {
        success: CheckCircle,
        error: AlertCircle,
        warning: AlertTriangle,
        info: Info
    };
    const colors = {
        success: 'bg-accent/10 border-accent/20 text-accent',
        error: 'bg-destructive/10 border-destructive/20 text-destructive',
        warning: 'bg-primary/10 border-primary/20 text-primary',
        info: 'bg-accent/10 border-accent/20 text-accent'
    };
    const Icon = icons[toast.type];
    return (<div className={`flex items-start gap-3 p-4 rounded-xl border ${colors[toast.type]} ${isExiting ? 'opacity-0 translate-x-full' : 'opacity-100 translate-x-0'} transition-all duration-300`}>
      <Icon className="w-5 h-5 mt-0.5 flex-shrink-0"/>
      <div className="flex-1 min-w-0">
        <p className="text-sm font-medium text-foreground">{toast.title}</p>
        {toast.message && (<p className="text-sm text-foreground/60 mt-1">{toast.message}</p>)}
      </div>
      <button onClick={() => {
            setIsExiting(true);
            setTimeout(() => onDismiss(toast.id), 300);
        }} className="flex-shrink-0 p-1 rounded-lg text-foreground/40 hover:text-foreground hover:bg-muted/30 transition-colors">
        <X className="w-4 h-4"/>
      </button>
    </div>);
}
interface ToastContainerProps {
    toasts: ToastMessage[];
    onDismiss: (id: string) => void;
}
export function ToastContainer({ toasts, onDismiss }: ToastContainerProps) {
    return (<div className="fixed bottom-[calc(env(safe-area-inset-bottom)+4rem)] right-4 md:bottom-4 z-toast space-y-2 max-w-sm">
      {toasts.map((toast) => (<Toast key={toast.id} toast={toast} onDismiss={onDismiss}/>))}
    </div>);
}
let toastId = 0;
export function useToast() {
    const [toasts, setToasts] = useState<ToastMessage[]>([]);
    const addToast = (toast: Omit<ToastMessage, 'id'>) => {
        const id = `toast-${++toastId}`;
        setToasts(prev => [...prev, { ...toast, id }]);
    };
    const dismissToast = (id: string) => {
        setToasts(prev => prev.filter(t => t.id !== id));
    };
    const toast = {
        success: (title: string, message?: string) => addToast({ type: 'success', title, message }),
        error: (title: string, message?: string) => addToast({ type: 'error', title, message }),
        warning: (title: string, message?: string) => addToast({ type: 'warning', title, message }),
        info: (title: string, message?: string) => addToast({ type: 'info', title, message })
    };
    return { toasts, toast, dismissToast };
}
