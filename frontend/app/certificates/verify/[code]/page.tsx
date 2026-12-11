"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect, useState, useRef } from 'react';
import { useParams } from 'next/navigation';
import { certificateService } from '../../../../src/services/certificate.service';
import { ShieldCheck, Printer, Download, XCircle } from 'lucide-react';
import { toast } from "@/src/lib/toast";
export default function VerifyCertificatePage() {
    const params = useParams();
    const code = params.code as string;
    const [data, setData] = useState<any>(null);
    const [loading, setLoading] = useState(true);
    useEffect(() => {
        if (code) {
            verifyCert();
        }
    }, [code]);
    const verifyCert = async () => {
        try {
            const res = await certificateService.verifyCertificate(code);
            setData(res);
        }
        catch (error) {
            toast.error('Failed to verify certificate');
        }
        finally {
            setLoading(false);
        }
    };
    const handlePrint = () => {
        window.print();
    };
    if (loading)
        return <div className="min-h-dvh bg-background flex items-center justify-center text-muted-foreground/65">Verifying on Blockchain...</div>;
    if (!data?.isValid) {
        return (<div className="min-h-dvh bg-background flex items-center justify-center p-4">
              <div className="bg-destructive/10 border border-destructive/30 p-8 rounded-xl max-w-md text-center space-y-4">
                  <div className="w-20 h-20 bg-destructive/20 rounded-full flex items-center justify-center mx-auto mb-2">
                      <XCircle size={40} className="text-destructive"/>
                  </div>
                  <h1 className="text-2xl font-semibold text-destructive">Invalid Certificate</h1>
                  <p className="text-muted-foreground/60 text-sm leading-relaxed">{data?.message || 'The verification code provided is invalid or the certificate has been revoked.'}</p>
              </div>
          </div>);
    }
    const { details } = data;
    return (<div className="min-h-dvh bg-background py-8 px-4 sm:py-12 print:bg-white print:py-0 print:px-0">

        <div className="w-full mx-auto flex justify-end gap-4 mb-8 print:hidden">
            <button onClick={handlePrint} className="bg-card/20 hover:bg-card/30 text-foreground px-6 py-2.5 rounded-xl font-bold transition-all flex items-center gap-2">
                <Printer size={18}/> Print / Save PDF
            </button>
            <div className="bg-accent/20 text-accent border border-accent/30 px-6 py-2.5 rounded-xl font-bold flex items-center gap-2">
                <ShieldCheck size={18}/> Valid Verified
            </div>
        </div>

        <div className="max-w-[1122px] mx-auto bg-white text-foreground rounded-none md:rounded-lg relative overflow-hidden print:shadow-none print:w-[1122px] print:h-[793px] print:mx-0 flex flex-col justify-center items-center sm:aspect-[1.414/1] print:aspect-auto border-4 sm:border-[20px] border-background py-6 sm:py-0 print:py-0">

            <div className="absolute top-0 left-0 w-10 h-10 sm:w-24 sm:h-24 border-t-4 border-l-4 sm:border-t-8 sm:border-l-8 border-primary m-2 sm:m-8 opacity-20"/>
            <div className="absolute bottom-0 right-0 w-10 h-10 sm:w-24 sm:h-24 border-b-4 border-r-4 sm:border-b-8 sm:border-r-8 border-primary m-2 sm:m-8 opacity-20"/>

            <div className="text-center z-10 w-full px-4 sm:px-20">
                <h2 className="text-[10px] sm:text-2xl font-bold tracking-[0.2em] sm:tracking-[0.5em] text-muted-foreground/60 uppercase mb-2 sm:mb-8">Certificate of Completion</h2>

                <div className="mb-3 sm:mb-12">
                    <p className="text-[10px] sm:text-sm font-bold text-muted-foreground/65 uppercase tracking-widest mb-1 sm:mb-4">This is to certify that</p>
                    <h1 className="text-lg sm:text-6xl md:text-7xl font-semibold text-foreground font-serif" style={{ fontFamily: 'Georgia, serif' }}>
                        {details.recipient?.name || 'Student Name'}
                    </h1>
                </div>

                <div className="mb-3 sm:mb-12 max-w-3xl mx-auto">
                    <p className="text-[10px] sm:text-lg text-muted-foreground/60 leading-relaxed">
                        has successfully completed the requirements and is hereby awarded this certificate for the program:
                    </p>
                    <h3 className="text-sm sm:text-3xl font-semibold text-primary mt-1 sm:mt-4 leading-tight">{details.title}</h3>
                </div>

                <div className="flex justify-between items-end w-full mx-auto gap-2 border-t-2 border-border pt-2 sm:pt-8 mt-3 sm:mt-16">
                    <div className="text-left min-w-0">
                        <p className="font-bold text-[11px] sm:text-lg text-foreground/90 leading-tight">{details.issuer}</p>
                        <p className="text-[10px] sm:text-sm text-muted-foreground/65 uppercase tracking-wide sm:tracking-widest">Issuing Organization</p>
                    </div>

                    <div className="text-center shrink-0">
                        <div className="w-10 h-10 sm:w-24 sm:h-24 mx-auto bg-muted/30 p-1 sm:p-2 border border-border rounded-lg">
                            <img src={`https://api.qrserver.com/v1/create-qr-code/?size=150x150&data=https://edumap.app/certificates/verify/${details.verify_code}`} alt="QR Code" className="w-full h-full opacity-80 mix-blend-multiply"/>
                        </div>
                        <p className="text-[10px] text-muted-foreground/60 mt-1 sm:mt-2 font-mono truncate">{details.verify_code}</p>
                    </div>

                    <div className="text-right min-w-0">
                        <p className="font-bold text-[11px] sm:text-lg text-foreground/90 leading-tight">{new Date(details.issued_at).toLocaleDateString('en-US', { year: 'numeric', month: 'long', day: 'numeric' })}</p>
                        <p className="text-[10px] sm:text-sm text-muted-foreground/65 uppercase tracking-wide sm:tracking-widest">Date Issued</p>
                    </div>
                </div>

                {details.blockchain && (<div className="absolute bottom-2 sm:bottom-8 left-2 sm:left-8 text-left text-[10px] text-muted-foreground/60 font-mono max-w-[45%] sm:max-w-xs">
                        <p className="truncate">Secured on {details.blockchain.network}</p>
                        <p className="truncate">Block: {details.blockchain.block_height}</p>
                        <p className="truncate">Tx: {details.blockchain.tx_hash}</p>
                    </div>)}
            </div>
        </div>

    </div>);
}
