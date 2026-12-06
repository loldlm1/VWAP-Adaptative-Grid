#ifndef VWAP_GRID_DURABLE_MEMORY_MQH
#define VWAP_GRID_DURABLE_MEMORY_MQH
#include "BasketState.mqh"

// Schemas 9 and 10 are envelopes; the historical schema-8 basket layout is unchanged.
// A separate checked seal distinguishes initialized ownership from first use.
struct VGCloseEvidenceV9
  {
   long origin,trigger_ms,other_ms,pending_tag,linked_tag,uncertain_tag;
   double trigger_quote;
   ulong pending_member,linked_member,linked_order,linked_deal,uncertain_member,uncertain_order;
   VG_STRUCTURAL_CAUSE pending_cause;
  };
// A receipt is scoped to the durable owned request, never just a matching price.
#define VG_CLOSE_RECEIPT_CAPACITY 128
struct VGCloseReceipt
  {
   ulong member,order,response_deal;
   long tag;
   VG_STRUCTURAL_CAUSE cause;
  };
struct VGCloseEvidence
  {
   VGCloseEvidenceV9 core;
   ulong pending_response_deal;
   int receipt_count;
   bool receipt_overflow,legacy_unlinked;
   VGCloseReceipt receipts[VG_CLOSE_RECEIPT_CAPACITY];
  };
struct VGMemoryHeader
  {
   int schema,count;
   ulong scope;
   long generation,last_identity,last_handoff;
  };
struct VGMemorySeal
  {
   int schema;
   ulong scope,length,digest,basket_digest;
   long generation;
  };

void VGInitFlatRecord(VGBasketRecord &record)
  {
   ZeroMemory(record);
   record.schema=8; record.profile=-1; record.exit_policy=STRUCTURAL;
   record.profit_lock_percent=50.0; record.trail_reached=-1; record.phase=VG_FLAT;
  }

bool VGValidateCloseEvidenceV9(const VGBasketRecord &record,const VGCloseEvidenceV9 &proof)
  {
   if(proof.origin==0)
     return proof.trigger_ms==0 && proof.other_ms==0 && proof.pending_tag==0 && proof.pending_member==0 &&
            proof.pending_cause==VG_STRUCTURAL_UNKNOWN && proof.linked_deal==0 && proof.linked_order==0 &&
            proof.linked_member==0 && proof.linked_tag==0 && proof.trigger_quote==0.0 &&
            proof.uncertain_tag==0 && proof.uncertain_member==0 && proof.uncertain_order==0;
   if(record.phase==VG_FLAT || record.planning_policy!=ADAPTIVE_17 || proof.origin!=record.identity ||
      proof.trigger_ms<0 || proof.other_ms<0 || (proof.trigger_ms==0 && proof.other_ms==0)) return false;
   if(proof.trigger_ms>0 && (!VGValidNumber(proof.trigger_quote) || proof.trigger_quote<=0.0 ||
      !VGBoundaryReached(record.plan,proof.trigger_quote))) return false;
   if(proof.pending_tag==0)
     { if(proof.pending_member!=0 || proof.pending_cause!=VG_STRUCTURAL_UNKNOWN) return false; }
   else if(proof.pending_tag!=record.close_tag || proof.pending_member!=record.close_identifier ||
           proof.pending_member==0 ||
           (proof.pending_cause!=VG_STRUCTURAL_INTENT && proof.pending_cause!=VG_STRUCTURAL_OTHER) ||
           (proof.pending_cause==VG_STRUCTURAL_INTENT && (proof.trigger_ms==0 || proof.pending_tag<proof.trigger_ms)) ||
           (proof.pending_cause==VG_STRUCTURAL_OTHER && (proof.other_ms==0 || proof.pending_tag<proof.other_ms))) return false;
   if(proof.uncertain_tag==0)
     { if(proof.uncertain_member!=0 || proof.uncertain_order!=0) return false; }
   else
     {
      if(proof.trigger_ms<=0 || proof.uncertain_tag<proof.trigger_ms || proof.uncertain_member==0) return false;
      bool known=false;
      for(int i=0;i<record.member_count;i++) if(record.ids[i]==proof.uncertain_member) known=true;
      if(!known) return false;
     }
   if(proof.linked_deal==0) return proof.linked_order==0 && proof.linked_member==0 && proof.linked_tag==0;
   if(proof.linked_order==0 || proof.linked_member==0 || proof.trigger_ms==0 || proof.linked_tag<proof.trigger_ms) return false;
   for(int i=0;i<record.member_count;i++) if(record.ids[i]==proof.linked_member) return true;
   return false;
  }

bool VGReceiptMember(const VGBasketRecord &record,const ulong member)
  {
   if(record.member_count<0 || record.member_count>VG_MAX_MEMBERS) return false;
   for(int i=0;i<record.member_count;i++) if(record.ids[i]==member && member!=0) return true;
   return false;
  }

bool VGValidCloseReceipt(const VGBasketRecord &record,const VGCloseEvidenceV9 &core,const VGCloseReceipt &receipt)
  {
   return core.origin==record.identity && core.origin>0 && VGReceiptMember(record,receipt.member) &&
          receipt.tag>0 &&
          ((receipt.cause==VG_STRUCTURAL_INTENT && core.trigger_ms>0 && receipt.tag>=core.trigger_ms) ||
           (receipt.cause==VG_STRUCTURAL_OTHER && core.other_ms>0 && receipt.tag>=core.other_ms));
  }

bool VGValidateCloseEvidence(const VGBasketRecord &record,const VGCloseEvidence &proof)
  {
   if(record.member_count<0 || record.member_count>VG_MAX_MEMBERS ||
      !VGValidateCloseEvidenceV9(record,proof.core) || proof.receipt_count<0 ||
      proof.receipt_count>VG_CLOSE_RECEIPT_CAPACITY ||
      (proof.pending_response_deal!=0 && proof.core.pending_tag==0)) return false;
   if(proof.core.origin==0 && (proof.receipt_count!=0 || proof.receipt_overflow || proof.legacy_unlinked)) return false;
   for(int i=0;i<proof.receipt_count;i++)
     {
      const VGCloseReceipt r=proof.receipts[i];
      if(!VGValidCloseReceipt(record,proof.core,r)) return false;
      for(int j=0;j<i;j++)
         if((r.order!=0 && r.order==proof.receipts[j].order) ||
            (r.response_deal!=0 && r.response_deal==proof.receipts[j].response_deal) ||
            (r.member==proof.receipts[j].member && r.tag==proof.receipts[j].tag)) return false;
     }
   return true;
  }

// Called only after terminal/ledger reconciliation. Preserve the request's
// exact cause and response IDs before clearing its pending slot. A missing
// response ID is not a fabricated match: later exact history linkage is needed.
bool VGRememberResolvedClose(const VGBasketRecord &record,VGCloseEvidence &proof,const double remaining,const bool resolved)
  {
   if(!resolved || !VGValidNumber(remaining) || remaining< -1e-8 ||
      !VGValidNumber(record.close_volume) || record.close_volume<=0.0 ||
      remaining>record.close_volume+1e-8) return false;
   if(remaining>=record.close_volume-1e-8 || proof.core.pending_cause==VG_STRUCTURAL_UNKNOWN) return true;
   VGCloseReceipt r; ZeroMemory(r);
   r.member=proof.core.pending_member; r.tag=proof.core.pending_tag; r.cause=proof.core.pending_cause;
   r.order=record.close_order; r.response_deal=proof.pending_response_deal;
   if(r.member!=record.close_identifier || r.tag!=record.close_tag || !VGValidCloseReceipt(record,proof.core,r) ||
      proof.receipt_count<0 || proof.receipt_count>VG_CLOSE_RECEIPT_CAPACITY) return false;
   for(int i=0;i<proof.receipt_count;i++)
     {
      const VGCloseReceipt prior=proof.receipts[i];
      if((r.order!=0 && r.order==prior.order) || (r.response_deal!=0 && r.response_deal==prior.response_deal) ||
         (r.member==prior.member && r.tag==prior.tag))
         return r.member==prior.member && r.tag==prior.tag && r.cause==prior.cause &&
                r.order==prior.order && r.response_deal==prior.response_deal;
     }
   if(proof.receipt_count==VG_CLOSE_RECEIPT_CAPACITY) return false;
   proof.receipts[proof.receipt_count++]=r;
   return true;
  }

// The production reconciliation seam: retain proof before retiring the request.
// A receipt capacity/conflict is durable and blocks admission, not protective exits.
bool VGFinishCloseReconciliation(VGBasketRecord &record,VGCloseEvidence &proof,const double remaining,const bool resolved)
  {
   if(!resolved || record.close_ticket==0 || !VGValidNumber(record.close_volume) || record.close_volume<=0.0 ||
      !VGValidNumber(remaining) || remaining< -1e-8 || remaining>record.close_volume+1e-8) return false;
   if(record.planning_policy==ADAPTIVE_17 && proof.core.pending_cause!=VG_STRUCTURAL_UNKNOWN &&
      !VGRememberResolvedClose(record,proof,remaining,resolved)) proof.receipt_overflow=true;
   proof.core.pending_tag=0; proof.core.pending_member=0; proof.core.pending_cause=VG_STRUCTURAL_UNKNOWN;
   proof.pending_response_deal=0;
   record.close_ticket=0; record.close_order=0; record.close_identifier=0;
   record.close_volume=0.0; record.close_time=0; record.close_tag=0; record.close_retcode=0;
   return true;
  }

bool VGValidateMemoryPayload(const VGBasketRecord &record,const VGStructuralMemory &memory,const VGCloseEvidence &proof)
  {
   if(!VGValidateBasketRecord(record) || !VGValidateMemory(memory) || !VGValidateCloseEvidence(record,proof)) return false;
   if(record.phase!=VG_FLAT && (record.identity<=memory.last_handoff || record.identity>memory.last_identity)) return false;
   for(int i=0;i<memory.count;i++) if(memory.records[i].origin>memory.last_handoff) return false;
   return true;
  }

// FNV-1a is a bounded accidental-corruption check, not an authentication scheme.
// Hash actual persisted bytes, including the unchanged historical payload.
bool VGMemoryDigest(const string path,const int flags,const ulong offset,const ulong length,ulong &hash)
  {
   hash=0;
   const int handle=FileOpen(path,FILE_BIN|FILE_READ|flags);
   if(handle==INVALID_HANDLE) return false;
   uchar bytes[];
   bool ok=length>0 && length<=1048576 && offset<=FileSize(handle) &&
           length<=FileSize(handle)-offset && FileSeek(handle,(long)offset,SEEK_SET) &&
           ArrayResize(bytes,(int)length)==(int)length && FileReadArray(handle,bytes,0,(int)length)==length;
   FileClose(handle);
   if(!ok) return false;
   hash=1469598103934665603;
   for(int i=0;i<(int)length;i++) { hash^=(ulong)bytes[i]; hash*=1099511628211; }
   return true;
  }

bool VGReadMemorySeal(const string path,const int flags,const ulong scope,VGMemorySeal &seal)
  {
   ZeroMemory(seal);
   const int h=FileOpen(path,FILE_BIN|FILE_READ|flags);
   if(h==INVALID_HANDLE) return false;
   const bool ok=FileSize(h)==sizeof(seal) && FileReadStruct(h,seal)==sizeof(seal);
   FileClose(h);
   return ok && (seal.schema==9 || seal.schema==10) && seal.scope==scope && seal.generation>0 && seal.length>0 && seal.length<=1048576;
  }

// Decode only a complete, validated historical basket; never alter its files.
bool VGReadLegacyBasketState(const string path,const int flags,VGBasketRecord &record)
  {
   const int handle=FileOpen(path,FILE_BIN|FILE_READ|flags);
   if(handle==INVALID_HANDLE) return false;
   VGBasketRecord stored; ZeroMemory(stored);
   const ulong size=FileSize(handle);
   bool valid=false;
   if(size==sizeof(stored))
      valid=FileReadStruct(handle,stored)==sizeof(stored) && VGValidateBasketRecord(stored);
   else if(size==sizeof(VGBasketRecordV7))
     {
      VGBasketRecordV7 old7; ZeroMemory(old7);
      if(FileReadStruct(handle,old7)==sizeof(old7)) valid=VGMigrateBasketV7(old7,stored);
     }
   else if(size==sizeof(VGBasketRecordV6))
     {
      VGBasketRecordV6 old6; ZeroMemory(old6);
      if(FileReadStruct(handle,old6)==sizeof(old6)) valid=VGMigrateBasketV6(old6,stored);
     }
   else if(size==sizeof(VGBasketRecordV5))
     {
      VGBasketRecordV5 old5; ZeroMemory(old5);
      if(FileReadStruct(handle,old5)==sizeof(old5)) valid=VGMigrateBasketV5(old5,stored);
     }
   else
     {
      VGBasketRecordV4 old4; ZeroMemory(old4);
      if(size==sizeof(old4) && FileReadStruct(handle,old4)==sizeof(old4)) valid=VGMigrateBasketV4(old4,stored);
     }
   FileClose(handle);
   if(!valid) return false;
   record=stored;
   return true;
  }

bool VGReadMemoryEnvelope(const string path,const int flags,const VGMemorySeal &seal,
                          VGBasketRecord &record,VGStructuralMemory &memory,VGCloseEvidence &proof,bool &basket_valid)
  {
   basket_valid=false;
   const int h=FileOpen(path,FILE_BIN|FILE_READ|flags);
   if(h==INVALID_HANDLE) return false;
   VGMemoryHeader header; ZeroMemory(header);
   VGBasketRecord stored; ZeroMemory(stored);
   const ulong size=FileSize(h);
   bool ok=FileReadStruct(h,header)==sizeof(header) && header.schema==seal.schema && (header.schema==9 || header.schema==10) && header.scope==seal.scope &&
           header.generation==seal.generation && FileReadStruct(h,stored)==sizeof(stored);
   FileClose(h);
   ulong digest=0;
   if(!ok || !VGMemoryDigest(path,flags,sizeof(header),sizeof(stored),digest) ||
      digest!=seal.basket_digest || !VGValidateBasketRecord(stored)) return false;
   // A damaged memory section must not erase separately verified basket protection.
   basket_valid=true; record=stored;
   if(header.count<0 || header.count>VG_MEMORY_CAPACITY || size!=seal.length ||
      size!=sizeof(header)+sizeof(stored)+(header.schema==9 ? sizeof(VGCloseEvidenceV9) : sizeof(proof))+(ulong)header.count*sizeof(VGStructuralCorridor) ||
      !VGMemoryDigest(path,flags,0,size,digest) || digest!=seal.digest) return false;
   const int read_handle=FileOpen(path,FILE_BIN|FILE_READ|flags);
   if(read_handle==INVALID_HANDLE) return false;
   ZeroMemory(memory); ZeroMemory(proof);
   memory.count=header.count; memory.last_identity=header.last_identity; memory.last_handoff=header.last_handoff;
   ok=FileSeek(read_handle,sizeof(header)+sizeof(stored),SEEK_SET);
   if(ok && header.schema==9)
     {
      ok=FileReadStruct(read_handle,proof.core)==sizeof(VGCloseEvidenceV9);
      proof.legacy_unlinked=proof.core.origin!=0;
     }
   else if(ok) ok=FileReadStruct(read_handle,proof)==sizeof(proof);
   for(int i=0;ok && i<memory.count;i++) ok=FileReadStruct(read_handle,memory.records[i])==sizeof(VGStructuralCorridor);
   FileClose(read_handle);
   return ok && VGValidateMemoryPayload(record,memory,proof);
  }

bool VGLoadMemoryState(const string path,const int flags,const ulong scope,long &generation,
                       VGBasketRecord &record,VGStructuralMemory &memory,VGCloseEvidence &proof,bool &basket_valid)
  {
   basket_valid=false;
   const string tmp=path+".tmp",seal_path=path+".seal",prepared=seal_path+".tmp";
   // A prepared seal is a commit intent. Finish only a fully verified generation;
   // never discard an unsealed write or guess from a mismatched primary.
   if(FileIsExist(prepared,flags))
     {
      VGMemorySeal next,old;
      if(!VGReadMemorySeal(prepared,flags,scope,next))
        {
         // An unpublished first marker cannot revoke independently verified
         // historical protection, but never bypass a committed generation.
         if(!FileIsExist(seal_path,flags)) basket_valid=VGReadLegacyBasketState(path,flags,record);
         return false;
        }
      if(FileIsExist(seal_path,flags) && (!VGReadMemorySeal(seal_path,flags,scope,old) || (next.generation!=old.generation+1 || next.schema<old.schema))) return false;
      if(!FileIsExist(seal_path,flags) && next.generation!=1)
        {
         basket_valid=VGReadLegacyBasketState(path,flags,record);
         return false;
        }
      const bool pending_file=FileIsExist(tmp,flags);
      if(!VGReadMemoryEnvelope(pending_file ? tmp : path,flags,next,record,memory,proof,basket_valid))
        {
         // Prefer verified historical facts to an uncommitted first candidate.
         // Without valid history, keep any separately verified candidate basket.
         if(!FileIsExist(seal_path,flags) && VGReadLegacyBasketState(path,flags,record)) basket_valid=true;
         return false;
        }
      if(pending_file && !FileMove(tmp,flags,path,flags|FILE_REWRITE)) return false;
      if(!FileMove(prepared,flags,seal_path,flags|FILE_REWRITE)) return false;
     }
   if(!FileIsExist(seal_path,flags) && FileIsExist(tmp,flags))
     {
      // An unsealed migration cannot authorize admission or a write. The intact
      // historical primary may still prove members, intents and protective stops.
      basket_valid=VGReadLegacyBasketState(path,flags,record);
      return false;
     }
   VGMemorySeal seal;
   if(!VGReadMemorySeal(seal_path,flags,scope,seal)) return false;
   const bool valid=VGReadMemoryEnvelope(path,flags,seal,record,memory,proof,basket_valid);
   if(!valid || FileIsExist(tmp,flags)) return false;
   generation=seal.generation;
   return true;
  }

bool VGPrepareMemoryState(const string path,const int flags,const ulong scope,const long generation,
                          const VGBasketRecord &record,const VGStructuralMemory &memory,const VGCloseEvidence &proof)
  {
   const string tmp=path+".tmp",seal_path=path+".seal",prepared=seal_path+".tmp";
   if(!VGValidateMemoryPayload(record,memory,proof) || generation<0 || generation>=9223372036854775806 ||
      FileIsExist(tmp,flags) || FileIsExist(prepared,flags)) return false;
   VGMemorySeal old;
   if(generation>0)
     {
      VGBasketRecord prior; VGStructuralMemory prior_memory; VGCloseEvidence prior_proof; bool known=false;
      if(!VGReadMemorySeal(seal_path,flags,scope,old) || old.generation!=generation ||
         !VGReadMemoryEnvelope(path,flags,old,prior,prior_memory,prior_proof,known)) return false;
     }
   if(generation==0 && FileIsExist(seal_path,flags)) return false;
   VGMemoryHeader header; ZeroMemory(header);
   header.schema=10; header.scope=scope; header.generation=generation+1; header.count=memory.count;
   header.last_identity=memory.last_identity; header.last_handoff=memory.last_handoff;
   const int h=FileOpen(tmp,FILE_BIN|FILE_WRITE|flags);
   if(h==INVALID_HANDLE) return false;
   bool ok=FileWriteStruct(h,header)==sizeof(header) && FileWriteStruct(h,record)==sizeof(record) &&
           FileWriteStruct(h,proof)==sizeof(proof);
   for(int i=0;ok && i<memory.count;i++) ok=FileWriteStruct(h,memory.records[i])==sizeof(VGStructuralCorridor);
   FileFlush(h); FileClose(h);
   VGMemorySeal seal; ZeroMemory(seal); seal.schema=10; seal.scope=scope; seal.generation=header.generation;
   seal.length=sizeof(header)+sizeof(record)+sizeof(proof)+(ulong)memory.count*sizeof(VGStructuralCorridor);
   if(!ok || !VGMemoryDigest(tmp,flags,0,seal.length,seal.digest) ||
      !VGMemoryDigest(tmp,flags,sizeof(header),sizeof(record),seal.basket_digest)) return false;
   VGBasketRecord read_record; VGStructuralMemory read_memory; VGCloseEvidence read_proof; bool known=false;
   if(!VGReadMemoryEnvelope(tmp,flags,seal,read_record,read_memory,read_proof,known)) return false;
   const int marker=FileOpen(prepared,FILE_BIN|FILE_WRITE|flags);
   if(marker==INVALID_HANDLE) return false;
   ok=FileWriteStruct(marker,seal)==sizeof(seal); FileFlush(marker); FileClose(marker);
   VGMemorySeal checked;
   if(!ok || !VGReadMemorySeal(prepared,flags,scope,checked) || checked.schema!=seal.schema || checked.generation!=seal.generation ||
      checked.digest!=seal.digest || checked.basket_digest!=seal.basket_digest || checked.length!=seal.length) return false;
   return true;
  }

bool VGSaveMemoryState(const string path,const int flags,const ulong scope,long &generation,
                       const VGBasketRecord &record,const VGStructuralMemory &memory,const VGCloseEvidence &proof)
  {
   if(!VGPrepareMemoryState(path,flags,scope,generation,record,memory,proof)) return false;
   VGBasketRecord loaded; VGStructuralMemory restored; VGCloseEvidence restored_proof; bool known=false;
   long next=generation;
   if(!VGLoadMemoryState(path,flags,scope,next,loaded,restored,restored_proof,known) || next!=generation+1) return false;
   generation=next;
   return true;
  }
#endif
