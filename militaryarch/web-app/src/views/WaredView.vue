<script setup>
import { fetchWaredDocuments } from '@/api/documents';
import DocumentsTable from '@/components/DocumentsTable.vue';
import DocumentViewerDialog from '@/components/DocumentViewerDialog.vue';
import { useDocuments } from '@/composables/useDocuments';

const { documents, loading, error, range, selected, load, open, close } =
  useDocuments(fetchWaredDocuments);

function onSent() {
  close();
  load();
}
</script>

<template>
  <div class="flex h-full min-h-0 flex-col">
    <DocumentsTable
      :documents="documents"
      :loading="loading"
      :error="error"
      :range="range"
      party-label="الجهة المرسلة"
      @refresh="load"
      @range-change="load"
      @open="open"
    />

    <DocumentViewerDialog
      inbox="wared"
      :document="selected"
      @close="close"
      @sent="onSent"
    />
  </div>
</template>
